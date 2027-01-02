require "aws-sdk-s3"

class Resource
  class S3 < Resource
    class PublicOnly < Seahorse::Client::Plugin
      option(:xixo_through, default: nil)

      class Pool < Seahorse::Client::NetHttp::ConnectionPool
        @pools = {}
        @pools_mutex = Mutex.new

        attr_accessor :through

        def self.for(options = {}, through: nil)
          held = pool_options(options)

          @pools_mutex.synchronize do
            @pools[[ held, through ]] ||= new(held).tap { |pool| pool.through = through }
          end
        end

        def start_session(endpoint)
          super.tap do |session|
            peer = IPAddr.new(session.__getobj__.instance_variable_get(:@socket).io.to_io.remote_address.ip_address)
            next if PublicAddress.admitted?(peer, through)

            session.finish
            refusal = through.nil? ? "is not a public address" : "is not an address its transport reaches"
            raise PublicFetch::Blocked, "#{URI.parse(endpoint.to_s).host} answered from #{peer}, which #{refusal}"
          end
        end
      end

      class Handler < Seahorse::Client::NetHttp::Handler
        def pool_for(config)
          Pool.for(pool_options(config), through: config.xixo_through)
        end
      end

      handler(Handler, step: :send)
    end

    class PublicClient < Aws::S3::Client
      set_api(Aws::S3::Client.api)
      add_plugin(PublicOnly)
    end

    serves :storage
    accepts "*/*"

    def self.routable?
      true
    end

    def self.attaching
      {
        label: "Object storage",
        blurb: "Files in one bucket at Amazon S3, Cloudflare R2, Backblaze B2, Wasabi, MinIO, or Garage.",
        names: "The bucket's name", keyed: true,
        fields: [
          field("endpoint", "Where the bucket is", required: true, placeholder: "https://s3.amazonaws.com",
                help: "The S3 address your storage provider shows beside the bucket. Providers call it the endpoint."),
          field("region", "Region", value: "us-east-1", help: "The region your provider lists for the bucket. Cloudflare R2 uses auto."),
          field("prefix", "Only this folder", help: "Leave it empty to read the whole bucket."),
          field("force_path_style", "Address the bucket by path", kind: "boolean", value: "true",
                help: "On for MinIO and Garage. Off for AWS' own endpoints."),
          field("direct", "Send uploads and downloads straight to the bucket", kind: "boolean", value: "false",
                help: "The bucket must allow PUT from this xixo's address in its CORS rules."),
          field("access_key_id", "Access key", required: true, held: :credentials,
                help: "Make a key for xixo in your provider's settings, with access to this bucket only."),
          field("secret_access_key", "Secret key", required: true, secret: true,
                help: "Your provider shows it once, when you make the access key. xixo stores it encrypted.")
        ]
      }
    end

    def self.permitted_origins
      PublicAddress.origins(ENV.fetch("XIXO_S3_ORIGINS", ""))
    end

    def self.named?(target)
      permitted_origins.include?(PublicAddress.origin(target))
    end

    def self.command_schema
      {
        list: { prefix: "string?", continuation_token: "string?" },
        get: { key: "string", version_id: "string?" },
        keep: { key: "string" },
        put: { key: "string", body: "bytes" }
      }
    end

    def bucket
      key
    end

    def command_list(prefix: nil, continuation_token: nil)
      page = s3 do |client|
        client.list_objects_v2(
          bucket: bucket,
          prefix: within_prefix(prefix),
          continuation_token: continuation_token.presence,
          max_keys: 1000
        )
      end

      {
        "objects" => page.contents.map do |object|
          { "key" => object.key, "size" => object.size, "last_modified" => object.last_modified }
        end,
        "continuation_token" => page.next_continuation_token
      }
    end

    def command_get(key:, version_id: nil)
      object = s3 do |client|
        client.get_object(bucket: bucket, key: within_prefix(key), version_id: version_id.presence,
                          range: "bytes=0-#{GLIMPSE_BYTES - 1}")
      end

      size = object.content_range.to_s[%r{/(\d+)\z}, 1] || object.content_length

      glimpse(key, object.body.read, size)
    end

    def command_keep(key:) = kept(key)

    def command_put(key:, body:)
      upload(within_prefix(key), body)
    end

    def check!
      s3 { |client| client.head_bucket(bucket: bucket) }
      true
    end

    BROWSER_SENDS = %w[content-type x-amz-checksum-sha256].freeze
    PREFLIGHT_MOST = 64.kilobytes
    OPEN_TO_BROWSERS_FOR = 6.hours

    def keeps_browsers_out?(from)
      return false unless direct?

      noted = "s3/open-to-browsers/#{Current.tenant&.id}/#{id}/#{Digest::SHA256.hexdigest("#{from} #{details.to_json}")}"
      return false if Rails.cache.read(noted)

      answer = preflight(from)
      methods = answer["access-control-allow-methods"].to_s.upcase.split(/\s*,\s*/)
      headers = answer["access-control-allow-headers"].to_s.downcase.split(/\s*,\s*/)
      open = [ from, "*" ].include?(answer["access-control-allow-origin"].to_s) &&
             (methods & %w[PUT *]).any? && (headers.include?("*") || (BROWSER_SENDS - headers).empty?)

      Rails.cache.write(noted, true, expires_in: OPEN_TO_BROWSERS_FOR) if open
      !open
    rescue Resource::Failed
      false
    end

    def preflight(from)
      style = details.fetch("force_path_style", true) ? "/#{bucket}" : ""
      asked_at = "#{origin}#{style}/#{details['prefix']}xixo-cors-check"
      pinned = PublicAddress.pinned!(asked_at, allow_private: PublicAddress.allowed? || self.class.named?(asked_at))

      PublicAddress.start(pinned, open_timeout: 5, read_timeout: 15) do |http|
        asked = Net::HTTP::Options.new(pinned.uri.request_uri)
        asked["Origin"] = from
        asked["Access-Control-Request-Method"] = "PUT"
        asked["Access-Control-Request-Headers"] = BROWSER_SENDS.join(",")

        http.request(asked) do |response|
          read = 0
          response.read_body { |chunk| raise Resource::Failed, "#{key}: the bucket answered a preflight with too much" if (read += chunk.bytesize) > PREFLIGHT_MOST }
        end.to_hash.transform_values(&:first)
      end
    rescue PublicAddress::Blocked => e
      raise PublicFetch::Blocked, "#{key}: #{e.message}"
    rescue PublicAddress::Unresolvable, Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, OpenSSL::SSL::SSLError => e
      raise Resource::Failed, "#{key}: #{e.class} asking the bucket about its CORS rules"
    end

    def each_page(cursor: nil, prefix: nil, walk: nil)
      loop do
        page = s3 do |client|
          client.list_objects_v2(
            bucket: bucket,
            prefix: within_prefix(prefix),
            continuation_token: cursor.presence,
            max_keys: 1000
          )
        end

        cursor = page.next_continuation_token
        yield page.contents, cursor

        break unless page.is_truncated
      end
    end

    def object_for(name)
      within_prefix(name)

      head = s3 { |client| client.head_object(bucket: bucket, key: name.to_s) }

      Aws::S3::Types::Object.new(key: name.to_s, etag: head.etag, size: head.content_length,
                                 last_modified: head.last_modified)
    end

    def locator_for(object)
      { "bucket" => bucket, "key" => object.key, "etag" => object.etag&.delete('"') }
    end

    def locator_key_for(object)
      object.key
    end

    def download(locator)
      s3 { |client| client.get_object(bucket: locator.fetch("bucket"), key: locator.fetch("key")) }.body
    end

    def empty!
      folder = details["prefix"].to_s

      raise Refused, "#{key} has no folder of its own to empty" if folder.blank?

      loop do
        page = s3 { |client| client.list_objects_v2(bucket: bucket, prefix: folder, max_keys: 1000) }
        held = page.contents.map(&:key)

        break if held.empty?

        held.each { |name| s3 { |client| client.delete_object(bucket: bucket, key: name) } }
      end
    end

    DIRECT_MOST = 4_900.megabytes
    READABLE_FOR = 6.hours

    def direct?
      via.nil? && details["direct"] == true
    end

    PART = 64.megabytes
    PARTS_MOST = 10_000

    def direct_as(size, parts: false, fingerprinted: false)
      return nil unless direct?
      return :whole if fingerprinted && size <= DIRECT_MOST
      return PART if parts && size > PART * 2 && size <= PART * PARTS_MOST

      :whole if size <= DIRECT_MOST
    end

    def start_parts(key, mime:)
      raise Refused, "#{self.key}: #{key} is outside #{details['prefix']}" unless landing(key) == key.to_s

      s3 { |client| client.create_multipart_upload(bucket: bucket, key: key.to_s, content_type: mime.to_s) }.upload_id
    end

    def part_ticket(key, upload_id:, number:, size:, expires_in: 3600)
      raise Refused, "#{self.key}: #{key} is outside #{details['prefix']}" unless landing(key) == key.to_s

      url, headers = signer.presigned_request(:upload_part, bucket: bucket, key: key.to_s, upload_id: upload_id,
                                                            part_number: number.to_i, content_length: size.to_i,
                                                            expires_in: expires_in.to_i, whitelist_headers: %w[content-length])

      { "method" => "PUT", "url" => url, "headers" => headers }
    end

    def parts(key, upload_id)
      held = []
      marker = nil

      loop do
        page = client.list_parts(bucket: bucket, key: key.to_s, upload_id: upload_id, part_number_marker: marker)
        held.concat(page.parts.map { |part| { "number" => part.part_number, "size" => part.size, "etag" => part.etag } })
        break unless page.is_truncated

        marker = page.next_part_number_marker
      end

      held
    rescue Aws::S3::Errors::NoSuchUpload
      nil
    rescue Aws::Errors::ServiceError, Seahorse::Client::NetworkingError => e
      raise Resource::Failed, "#{self.key}: #{e.message}"
    end

    def join(key, upload_id, parts)
      listed = parts.sort_by { |part| part["number"] }.map { |part| { part_number: part["number"], etag: part["etag"] } }

      s3 do |client|
        client.complete_multipart_upload(bucket: bucket, key: key.to_s, upload_id: upload_id, multipart_upload: { parts: listed })
      end
    end

    def abandon(key, upload_id)
      client.abort_multipart_upload(bucket: bucket, key: key.to_s, upload_id: upload_id)
    rescue Aws::S3::Errors::NoSuchUpload
      nil
    rescue Aws::Errors::ServiceError, Seahorse::Client::NetworkingError => e
      raise Resource::Failed, "#{self.key}: #{e.message}"
    end

    def ticket(key, size:, mime:, digest: nil, expires_in: 3600)
      raise Refused, "#{self.key}: #{key} is outside #{details['prefix']}" unless landing(key) == key.to_s
      raise Refused, "#{self.key} takes at most #{DIRECT_MOST} bytes in one upload" if size.to_i > DIRECT_MOST

      asked = { bucket: bucket, key: key.to_s, content_length: size.to_i, content_type: mime.to_s, expires_in: expires_in.to_i,
                whitelist_headers: %w[content-length content-type] }
      asked[:checksum_sha256] = [ [ digest ].pack("H*") ].pack("m0") if digest.present?

      url, headers = signer.presigned_request(:put_object, **asked)

      { "method" => "PUT", "url" => url, "headers" => headers.merge("content-type" => mime.to_s) }
    end

    def address(locator, type:, disposition:)
      return nil unless direct? && locator["bucket"] == bucket && landing(locator["key"]) == locator["key"]

      signer.presigned_url(:get_object, bucket: bucket, key: locator.fetch("key"), expires_in: READABLE_FOR.to_i,
                                        response_content_type: type, response_content_disposition: disposition)
    end

    def origin
      endpoint = URI(details.fetch("endpoint"))
      host = details.fetch("force_path_style", true) ? endpoint.host : "#{bucket}.#{endpoint.host}"
      port = endpoint.port == endpoint.default_port ? "" : ":#{endpoint.port}"

      "#{endpoint.scheme}://#{host}#{port}"
    end

    def arrived(key)
      head = client.head_object(bucket: bucket, key: within_prefix(key))

      { "bucket" => bucket, "key" => key.to_s, "etag" => head.etag&.delete('"'), "size" => head.content_length }
    rescue Aws::S3::Errors::NotFound, Aws::S3::Errors::NoSuchKey
      nil
    rescue Aws::Errors::ServiceError, Seahorse::Client::NetworkingError => e
      raise Resource::Failed, "#{self.key}: #{e.message}"
    end

    def discard(key)
      s3 { |client| client.delete_object(bucket: bucket, key: within_prefix(key)) }
    end

    def landing(path)
      folder = details["prefix"].to_s
      held = path.to_s

      folder.blank? || held.start_with?(folder) ? held : "#{folder}#{held.delete_prefix('/')}"
    end

    def upload(key, body)
      raise Refused, "#{self.key}: #{key} is outside #{details['prefix']}" unless landing(key) == key.to_s

      room!(body)

      written = s3 { |client| client.put_object(bucket: bucket, key: key, body: body) }

      { "bucket" => bucket, "key" => key, "etag" => written.etag&.delete('"') }
    end

    def client
      @client ||= connection
    end

    private


      def connection
        endpoint = reached(details.fetch("endpoint"))
        inside = via.nil? && (PublicAddress.allowed? || self.class.named?(endpoint))
        PublicAddress.permitted!(endpoint, allow_private: inside, through: through)

        inside ? Aws::S3::Client.new(**options(endpoint)) : PublicClient.new(**options(endpoint), xixo_through: through)
      rescue PublicAddress::Blocked => e
        raise PublicFetch::Blocked, "#{key}: #{e.message}"
      rescue PublicAddress::Unresolvable => e
        raise Resource::Failed, "#{key}: #{e.message}"
      end

      def signer
        Aws::S3::Presigner.new(client: Aws::S3::Client.new(**options(details.fetch("endpoint"))))
      end

      def options(endpoint)
        {
          endpoint: endpoint,
          region: details.fetch("region", "us-east-1"),
          access_key_id: credentials.fetch("access_key_id"),
          secret_access_key: credentials.fetch("secret_access_key"),
          force_path_style: details.fetch("force_path_style", true)
        }
      end

      def s3
        yield client
      rescue Aws::Errors::ServiceError, Seahorse::Client::NetworkingError => e
        raise Resource::Failed, "#{key}: #{e.message}"
      end
  end
end

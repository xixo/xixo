require "aws-sdk-s3"
require "monitor"
require "stringio"

class FakeS3
  ENDPOINT = "http://s3.fake".freeze

  Object = Struct.new(:key, :size, :last_modified, :etag)
  Listing = Struct.new(:contents, :next_continuation_token, :is_truncated)
  Body = Struct.new(:body, :etag, :content_length, :content_range)
  Written = Struct.new(:etag)
  Started = Struct.new(:upload_id)
  Part = Struct.new(:part_number, :size, :etag)
  Parts = Struct.new(:parts, :is_truncated, :next_part_number_marker)
  Head = Struct.new(:etag, :content_length, :last_modified)

  class << self
    def store
      @store ||= new
    end

    def reset!
      @store = nil
    end

    def for(endpoint)
      endpoint.to_s == ENDPOINT ? store : Unreachable.new(endpoint)
    end
  end

  class Unreachable
    def initialize(endpoint)
      @endpoint = endpoint
    end

    def method_missing(name, *, **)
      raise Seahorse::Client::NetworkingError.new(
        Errno::ECONNREFUSED.new(@endpoint.to_s), "could not reach #{@endpoint}"
      )
    end

    def respond_to_missing?(*) = true
  end

  def initialize
    @lock = Monitor.new
    @buckets = {}
    @uploads = {}
    @allowed = {}
  end

  def create_bucket(bucket:, **)
    @lock.synchronize { @buckets[bucket] ||= {} }

    Written.new(nil)
  end

  def delete_bucket(bucket:, **)
    @lock.synchronize do
      held!(bucket)
      @buckets.delete(bucket)
    end

    Written.new(nil)
  end

  def head_bucket(bucket:, **)
    @lock.synchronize { held!(bucket) }

    Written.new(nil)
  end

  def put_object(bucket:, key:, body:, **)
    bytes = body.respond_to?(:read) ? body.read : body.to_s

    @lock.synchronize do
      @buckets[bucket] ||= {}
      @buckets[bucket][key] = { bytes: bytes, at: Time.current, etag: digest(bytes) }
    end

    Written.new(digest(bytes))
  end

  def get_object(bucket:, key:, range: nil, **)
    held = @lock.synchronize do
      held!(bucket)
      @buckets[bucket][key] or raise missing(Aws::S3::Errors::NoSuchKey, "no key #{key}")
    end

    bytes = held[:bytes]
    return Body.new(StringIO.new(bytes), held[:etag], bytes.bytesize) if range.nil?

    first, last = range[/\Abytes=(\d+-\d+)\z/, 1].split("-").map(&:to_i)
    served = bytes.byteslice(first..last).to_s

    Body.new(StringIO.new(served), held[:etag], served.bytesize,
             "bytes #{first}-#{first + served.bytesize - 1}/#{bytes.bytesize}")
  end

  def head_object(bucket:, key:, **)
    held = @lock.synchronize do
      held!(bucket)
      @buckets[bucket][key] or raise missing(Aws::S3::Errors::NotFound, "no key #{key}")
    end

    Head.new(%("#{held[:etag]}"), held[:bytes].bytesize, held[:at])
  end

  def delete_object(bucket:, key:, **)
    @lock.synchronize do
      held!(bucket)
      @buckets[bucket].delete(key)
    end

    Written.new(nil)
  end

  def create_multipart_upload(bucket:, key:, **)
    id = SecureRandom.hex(8)

    @lock.synchronize do
      held!(bucket)
      @uploads[id] = { bucket: bucket, key: key, parts: {} }
    end

    Started.new(id)
  end

  def upload_part(bucket:, key:, upload_id:, part_number:, body:, **)
    bytes = body.respond_to?(:read) ? body.read : body.to_s

    @lock.synchronize { begun!(bucket, key, upload_id)[:parts][part_number] = bytes }

    Written.new(%("#{digest(bytes)}"))
  end

  def list_parts(bucket:, key:, upload_id:, part_number_marker: nil, max_parts: 1000, **)
    @lock.synchronize do
      numbers = begun!(bucket, key, upload_id)[:parts].keys.sort.select { |number| number > part_number_marker.to_i }
      page = numbers.first(max_parts)
      held = @uploads[upload_id][:parts]

      Parts.new(page.map { |number| Part.new(number, held[number].bytesize, %("#{digest(held[number])}")) },
                numbers.size > page.size, page.last)
    end
  end

  def complete_multipart_upload(bucket:, key:, upload_id:, multipart_upload:, **)
    @lock.synchronize do
      begun = begun!(bucket, key, upload_id)
      bytes = multipart_upload.fetch(:parts).map do |part|
        held = begun[:parts].fetch(part.fetch(:part_number))
        raise missing(Aws::S3::Errors::InvalidPart, "part #{part[:part_number]}") unless part[:etag] == %("#{digest(held)}")

        held
      end.join

      @buckets[bucket][key] = { bytes: bytes, at: Time.current, etag: digest(bytes) }
      @uploads.delete(upload_id)
    end

    Written.new(nil)
  end

  def abort_multipart_upload(bucket:, key:, upload_id:, **)
    @lock.synchronize do
      begun!(bucket, key, upload_id)
      @uploads.delete(upload_id)
    end

    Written.new(nil)
  end

  def allow_only(bucket, origin)
    @lock.synchronize { @allowed[bucket] = origin }
  end

  def preflight(bucket, from)
    allowed = @lock.synchronize { @allowed.fetch(bucket, from) }

    return {} unless allowed == from

    { "access-control-allow-origin" => from, "access-control-allow-methods" => "PUT",
      "access-control-allow-headers" => "content-type, x-amz-checksum-sha256" }
  end

  def open_uploads
    @lock.synchronize { @uploads.keys }
  end

  def list_objects_v2(bucket:, prefix: nil, continuation_token: nil, max_keys: 1000, **)
    @lock.synchronize do
      held!(bucket)

      keys = @buckets[bucket].keys.sort
      keys = keys.select { |key| key.start_with?(prefix.to_s) } if prefix.present?
      keys = keys.drop_while { |key| key <= continuation_token } if continuation_token.present?

      page = keys.first(max_keys)
      more = keys.size > page.size

      Listing.new(page.map { |key| object_for(bucket, key) }, more ? page.last : nil, more)
    end
  end

  private

    def object_for(bucket, key)
      held = @buckets[bucket][key]

      Object.new(key, held[:bytes].bytesize, held[:at], held[:etag])
    end

    def begun!(bucket, key, upload_id)
      begun = @uploads[upload_id]

      return begun if begun && begun[:bucket] == bucket && begun[:key] == key

      raise missing(Aws::S3::Errors::NoSuchUpload, "no upload #{upload_id}")
    end

    def held!(bucket)
      return if @buckets.key?(bucket)

      raise missing(Aws::S3::Errors::NoSuchBucket, "no bucket #{bucket}")
    end

    def missing(kind, message)
      kind.new(Seahorse::Client::RequestContext.new, message)
    end

    def digest(bytes)
      Digest::MD5.hexdigest(bytes)
    end
end

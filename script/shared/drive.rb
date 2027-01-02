require "net/http"
require "json"
require "uri"
require "cgi"
require "securerandom"
require "digest"
require "base64"
require "openssl"

XIXO_PORT = ENV.fetch("SHARED_XIXO_PORT", "8280")
MASKS = "http://id.shared.localhost:#{ENV.fetch("SHARED_MASKS_PORT", "8281")}".freeze
FRONT = "http://xixo-shared.localhost:#{XIXO_PORT}".freeze
PASSWORD = "shared-password-1!".freeze
RESULTS = []

class Browser
  def initialize
    @jars = Hash.new { |held, key| held[key] = {} }
  end

  def request(method, url, body: nil, json: nil, form: nil, headers: {})
    uri = URI(url)
    http = Net::HTTP.new(uri.host, uri.port)
    http.read_timeout = 120
    klass = { get: Net::HTTP::Get, post: Net::HTTP::Post, delete: Net::HTTP::Delete }.fetch(method)
    asked = klass.new(uri.request_uri)
    jar = @jars["#{uri.host}:#{uri.port}"]
    asked["Cookie"] = jar.map { |name, value| "#{name}=#{value}" }.join("; ") if jar.any?
    headers.each { |name, value| asked[name] = value }

    if json
      asked["Content-Type"] = "application/json"
      asked["Accept"] = headers["Accept"] || "application/json"
      asked.body = JSON.generate(json)
    elsif form
      asked["Content-Type"] = "application/x-www-form-urlencoded"
      asked.body = URI.encode_www_form(form)
    elsif body
      asked.body = body
    end

    answer = http.request(asked)
    Array(answer.get_fields("set-cookie")).each do |line|
      name, value = line.split(";").first.split("=", 2)
      value.to_s.empty? ? jar.delete(name) : jar[name] = value
    end
    answer
  end

  def get(url, **options) = request(:get, url, **options)
  def post(url, **options) = request(:post, url, **options)

  def follow(answer, from:, within: nil, limit: 12)
    at = from

    limit.times do
      return [ answer, at ] unless answer.is_a?(Net::HTTPRedirection)

      target = URI.join(at, answer["location"]).to_s
      return [ answer, target ] if within && !target.start_with?(within)

      at = target
      answer = get(at)
    end

    [ answer, at ]
  end
end

def check(name)
  outcome = yield
  RESULTS << [ name, outcome ]
  puts "#{outcome == true ? 'ok  ' : 'FAIL'} #{name}#{outcome == true ? '' : " -> #{outcome.inspect[0, 400]}"}"
rescue StandardError => e
  RESULTS << [ name, e ]
  puts "FAIL #{name} -> #{e.class}: #{e.message[0, 400]}"
end

def auth_data(answer)
  raw = answer.body.to_s[/data-auth="([^"]*)"/, 1]
  raw && JSON.parse(CGI.unescapeHTML(raw))
end

def totp(secret)
  alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"
  bits = secret.upcase.delete("= ").chars.map { |char| alphabet.index(char).to_s(2).rjust(5, "0") }.join
  key = [ bits[0, bits.length / 8 * 8] ].pack("B*")
  digest = OpenSSL::HMAC.digest("SHA1", key, [ Time.now.to_i / 30 ].pack("Q>"))
  offset = digest[-1].ord & 0xf

  ((digest[offset, 4].unpack1("N") & 0x7fffffff) % 1_000_000).to_s.rjust(6, "0")
end

def sign_in(browser, nickname)
  browser.post("#{MASKS}/login", json: { event: "identify", identifier: nickname })
  body = JSON.parse(browser.post("#{MASKS}/login", json: { event: "password", password: PASSWORD }).body)

  if body["prompt"] == "protect"
    secret = body.dig("protection", "otp", "secret").to_s.delete(" ")
    browser.post("#{MASKS}/login", json: { event: "protect:otp", code: totp(secret) }) if body.dig("protection", "required") && !secret.empty?
    body = JSON.parse(browser.post("#{MASKS}/login", json: { event: "protect:done", kept: "1" }).body)
  end

  body
end

def through_masks(browser, url)
  answer, at = browser.follow(browser.get(url), from: url, within: MASKS)

  3.times do
    data = auth_data(answer) unless answer.is_a?(Net::HTTPRedirection)
    break unless data && data["prompt"] == "consent"

    posted = browser.post("#{MASKS}/login", form: { event: "consent", approve: "yes", rid: data["rid"] })
    answer, at = browser.follow(posted, from: "#{MASKS}/login", within: MASKS)
  end

  [ answer, at ]
end

def tenant(key, path = "")
  "http://#{key}.xixo-shared.localhost:#{XIXO_PORT}#{path}"
end

def claims(jwt)
  JSON.parse(Base64.urlsafe_decode64(jwt.split(".")[1] + "=" * (-jwt.split(".")[1].length % 4)))
end

owner = Browser.new
sign_in(owner, "owner")

check "the front door asks masks for one connection that covers every tenant and itself" do
  started = owner.get("#{FRONT}/auth/handshake")
  @handshake = started["location"].to_s
  @connected = !@handshake.start_with?(MASKS)
  next true if @connected

  asked = URI.decode_www_form(URI(@handshake).query.to_s)
  resource = asked.assoc("resource")&.last

  callbacks = asked.filter_map { |name, value| value if name == "redirect_uris" }

  (resource == "http://{organization}.xixo-shared.localhost:#{XIXO_PORT}/mcp" && callbacks.include?("#{FRONT}/auth/callback")) ||
    [ started.code, @handshake[0, 400] ]
end

check "a masks manager approves the one connection, and xixo keeps it" do
  next true if @connected

  page = owner.get(@handshake)
  hid = page.body[/name="hid"[^>]*value="([^"]*)"/, 1]
  shown = page.body[/name="shown"[^>]*value="([^"]*)"/, 1]
  next [ page.code, page.body.gsub(/\s+/, " ")[0, 600] ] if hid.nil?

  @covers = page.body.include?("covers all of them")
  sleep 6
  approved = owner.post("#{MASKS}/handshake", form: { approve: "yes", hid: hid, shown: shown })
  back = approved["location"].to_s
  next [ approved.code, approved.body.to_s.gsub(/\s+/, " ")[0, 400] ] unless back.start_with?(FRONT)

  landed = owner.get(back)
  landed.is_a?(Net::HTTPRedirection) || [ landed.code, landed.body.to_s.gsub(/\s+/, " ")[0, 400] ]
end

check "the approval page says the connection covers every organization" do
  @connected || @covers == true
end

def read_catalog(browser, key)
  page = browser.get(tenant(key, "/"), headers: { "Accept" => "text/html" })
  page, = browser.follow(page, from: tenant(key, "/"), within: tenant(key))
  token = page.body.to_s[/name="csrf-token" content="([^"]*)"/, 1]
  return [ :no_token, page.code, page.body.to_s.gsub(/<[^>]+>/, " ").gsub(/\s+/, " ")[0, 200] ] if token.nil?

  answer = browser.post(tenant(key, "/graphql"), json: { query: "{ tenant { subdomain } }" },
                                               headers: { "X-CSRF-Token" => CGI.unescapeHTML(token) })

  JSON.parse(answer.body).dig("data", "tenant", "subdomain") == key || [ answer.code, answer.body[0, 300] ]
end

def session_at(browser, key)
  JSON.parse(browser.get(tenant(key, "/auth/session"), headers: { "Accept" => "application/json" }).body)
end

def web_sign_in(browser, key)
  started = browser.get(tenant(key, "/auth"))
  answer, at = through_masks(browser, URI.join(tenant(key), started["location"].to_s).to_s)
  return [ :stuck, answer.code, auth_data(answer)&.slice("prompt", "error", "warnings"), at[0, 200] ] unless at.start_with?(tenant(key))

  [ :back, browser.get(at), at ]
end

ada = Browser.new
sign_in(ada, "ada")

check "the second tenant is already connected, with nothing done for it" do
  held = session_at(Browser.new, "globex")

  held["connected"] != false && held["handshake"].nil? || held
end

check "ada signs in at acme, her own tenant, and is its administrator" do
  kind, answer, at = web_sign_in(ada, "acme")
  next [ kind, answer, at ] unless kind == :back

  held = session_at(ada, "acme")
  (held["signed_in"] == true && held.dig("organization", "key") == "acme") || [ answer.code, at[0, 200], held ]
end

check "ada reads acme's catalog with her browser session" do
  read_catalog(ada, "acme")
end

check "ada is refused at globex, where she is not a member" do
  kind, answer, at = web_sign_in(ada, "globex")
  held = session_at(ada, "globex")
  refused = kind == :back ? at.include?("error=access_denied") : true

  (refused && held["signed_in"] != true) || [ kind, at.to_s[0, 300], held ]
end

check "ada's acme cookies are nobody at globex" do
  thief = Browser.new
  jar = ada.instance_variable_get(:@jars)["acme.xixo-shared.localhost:#{XIXO_PORT}"]
  thief.instance_variable_get(:@jars)["globex.xixo-shared.localhost:#{XIXO_PORT}"].merge!(jar)

  held = session_at(thief, "globex")
  read = read_catalog(thief, "globex")

  (held["signed_in"] != true && read != true) || [ held, read ]
end

bob = Browser.new
sign_in(bob, "bob")

check "bob signs in at globex and reads globex's catalog" do
  kind, answer, at = web_sign_in(bob, "globex")
  next [ kind, answer, at ] unless kind == :back

  read_catalog(bob, "globex")
end

check "acme publishes its own address as the resource, and the one masks as its server" do
  @metadata = JSON.parse(Browser.new.get(tenant("acme", "/.well-known/oauth-protected-resource/mcp")).body)

  (@metadata["resource"] == tenant("acme", "/mcp") && @metadata["authorization_servers"] == [ MASKS ]) || @metadata
end

AGENT_CALLBACK = "http://127.0.0.1:9797/callback".freeze

check "an agent registers itself with masks" do
  answer = Browser.new.post("#{MASKS}/register", json: {
    client_name: "Shared run agent", redirect_uris: [ AGENT_CALLBACK ], grant_types: %w[authorization_code refresh_token],
    token_endpoint_auth_method: "none", scope: "xixo:catalog:read offline_access"
  })
  @agent = JSON.parse(answer.body)

  @agent["client_id"].to_s != "" || [ answer.code, @agent ]
end

def agent_asks(browser, key)
  verifier = SecureRandom.urlsafe_base64(48)
  query = URI.encode_www_form(
    response_type: "code", client_id: @agent["client_id"], redirect_uri: AGENT_CALLBACK,
    scope: "xixo:catalog:read offline_access", resource: tenant(key, "/mcp"), state: "shared",
    code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false), code_challenge_method: "S256"
  )
  answer, at = through_masks(browser, "#{MASKS}/authorize?#{query}")
  code = at.start_with?(AGENT_CALLBACK) ? URI.decode_www_form(URI(at).query.to_s).assoc("code")&.last : nil

  [ code, verifier, answer, at ]
end

def agent_token(code, verifier, **more)
  answer = Browser.new.post("#{MASKS}/token", form: {
    grant_type: "authorization_code", code: code, redirect_uri: AGENT_CALLBACK, client_id: @agent["client_id"],
    code_verifier: verifier, **more
  })

  JSON.parse(answer.body)
end

check "the agent asks only for acme's address and gets a token that names acme" do
  code, verifier, answer, at = agent_asks(ada, "acme")
  next [ answer.code, auth_data(answer)&.slice("prompt", "error"), at[0, 300] ] if code.nil?

  @held = agent_token(code, verifier)
  inside = claims(@held["access_token"])

  (inside["aud"] == tenant("acme", "/mcp") && inside.dig("org", "key") == "acme") || [ @held.except("access_token", "refresh_token"), inside ]
end

def bearer(token)
  { "Authorization" => "Bearer #{token}" }
end

check "the agent's token reads acme's catalog" do
  answer = Browser.new.post(tenant("acme", "/graphql"), json: { query: "{ tenant { subdomain } }" }, headers: bearer(@held["access_token"]))

  JSON.parse(answer.body).dig("data", "tenant", "subdomain") == "acme" || [ answer.code, answer.body[0, 300] ]
end

check "the agent's token opens an MCP session at acme" do
  answer = Browser.new.post(tenant("acme", "/mcp"), headers: bearer(@held["access_token"]).merge("Accept" => "application/json, text/event-stream"),
                            json: { jsonrpc: "2.0", id: 1, method: "initialize",
                                    params: { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "shared", version: "1" } } })

  answer.code == "200" || [ answer.code, answer.body.to_s[0, 300] ]
end

check "the agent's acme token is refused at globex" do
  answer = Browser.new.post(tenant("globex", "/graphql"), json: { query: "{ tenant { subdomain } }" }, headers: bearer(@held["access_token"]))

  (%w[401 403].include?(answer.code) && !answer.body.include?("globex\"")) || [ answer.code, answer.body[0, 300] ]
end

check "the agent gets no code for globex's address while ada is not a member" do
  code, _verifier, answer, at = agent_asks(ada, "globex")

  code.nil? || [ :code_issued, at[0, 200] ]
end

check "a code for acme's address makes no token for globex's" do
  code, verifier, = agent_asks(ada, "acme")
  refused = agent_token(code, verifier, resource: tenant("globex", "/mcp"))

  refused["error"] == "invalid_target" || refused.except("access_token", "refresh_token")
end

check "a refresh cannot move the agent's token to globex" do
  moved = Browser.new.post("#{MASKS}/token", form: { grant_type: "refresh_token", refresh_token: @held["refresh_token"],
                                                    client_id: @agent["client_id"], resource: tenant("globex", "/mcp") })

  JSON.parse(moved.body)["error"] == "invalid_target" || [ moved.code, moved.body[0, 300] ]
end

check "an address that no organization holds is nobody's resource" do
  code, _verifier, answer, at = agent_asks(ada, "nobody")

  (code.nil? && answer.code == "400") || [ answer.code, at[0, 200] ]
end

def front_door(browser)
  started = browser.get("#{FRONT}/auth")
  answer, at = through_masks(browser, URI.join(FRONT, started["location"].to_s).to_s)
  return [ :stuck, answer.code, at[0, 200] ] unless at.start_with?(FRONT)

  browser.get(at)
  browser.get("#{FRONT}/")
end

def text(answer)
  CGI.unescapeHTML(answer.body.to_s.gsub(/<style.*?<\/style>/m, " ").gsub(/<[^>]+>/, " ").gsub(/\s+/, " "))
end

check "the front door shows Sign in to a visitor" do
  page = Browser.new.get("#{FRONT}/")

  (page.code == "200" && text(page).include?("Sign in")) || [ page.code, text(page)[0, 200] ]
end

check "the front door serves nothing of a tenant" do
  codes = %w[/graphql /mcp /settings /link.sh].map { |path| Browser.new.get("#{FRONT}#{path}").code }

  codes.uniq == [ "404" ] || codes
end

check "ada signs in at the front door and sees her tenant and her invitation" do
  ada_front = Browser.new
  sign_in(ada_front, "ada")
  page = front_door(ada_front)
  @ada_front = ada_front
  next page unless page.respond_to?(:code)

  seen = text(page)
  (page.code == "200" && seen.include?("Acme") && seen.include?("Invited") && seen.include?("Globex") &&
    page.body.include?("href=\"http://acme.xixo-shared.localhost:#{XIXO_PORT}/auth/\"") &&
    !page.body.include?("globex.xixo-shared.localhost")) || [ page.code, page["location"], seen[0, 300] ]
end

check "opening her tenant from the front door asks for no password" do
  answer, at = through_masks(@ada_front, tenant("acme", "/auth"))
  next [ answer.code, at[0, 200] ] unless at.start_with?(tenant("acme"))

  @ada_front.get(at)
  session_at(@ada_front, "acme")["signed_in"] == true || session_at(@ada_front, "acme")
end

check "bob has one tenant, so the front door sends him straight to it" do
  bob_front = Browser.new
  sign_in(bob_front, "bob")
  page = front_door(bob_front)
  next page unless page.respond_to?(:code)

  (page.code == "302" && page["location"] == tenant("globex", "/auth/")) || [ page.code, page["location"], text(page)[0, 200] ]
end

check "cy belongs to no tenant and is offered one to create" do
  cy = Browser.new
  sign_in(cy, "cy")
  page = front_door(cy)
  next page unless page.respond_to?(:code)

  (page.code == "200" && text(page).include?("Create your xixo") && text(page).include?("Invite code")) || [ page.code, page["location"], text(page)[0, 200] ]
end

check "a front door session is nobody at a tenant, and a tenant session is nobody at the front door" do
  jars = @ada_front.instance_variable_get(:@jars)
  there = Browser.new
  there.instance_variable_get(:@jars)["globex.xixo-shared.localhost:#{XIXO_PORT}"].merge!(jars["xixo-shared.localhost:#{XIXO_PORT}"])
  back = Browser.new
  back.instance_variable_get(:@jars)["xixo-shared.localhost:#{XIXO_PORT}"].merge!(jars["acme.xixo-shared.localhost:#{XIXO_PORT}"])
  page = back.get("#{FRONT}/")

  (session_at(there, "globex")["signed_in"] != true && text(page).include?("Sign in") && !text(page).include?("Acme")) ||
    [ session_at(there, "globex"), page.code, text(page)[0, 200] ]
end

def b64(bytes) = Base64.urlsafe_encode64(bytes, padding: false)

def signed(key, header, payload)
  input = "#{b64(JSON.generate(header))}.#{b64(JSON.generate(payload))}"
  der = OpenSSL::ASN1.decode(key.sign(OpenSSL::Digest.new("SHA256"), input))
  raw = der.value.map { |part| part.value.to_s(2).rjust(32, "\x00".b)[-32, 32] }.join

  "#{input}.#{b64(raw)}"
end

def jwk(key)
  point = key.public_key.to_octet_string(:uncompressed)

  { "kty" => "EC", "crv" => "P-256", "x" => b64(point[1, 32]), "y" => b64(point[33, 32]) }
end

def machine_token(machine, key, **more)
  now = Time.now.to_i
  assertion = signed(key, { "alg" => "ES256", "kid" => "machine" },
                     { "iss" => machine["client_id"], "sub" => machine["client_id"], "aud" => MASKS, "iat" => now, "exp" => now + 60,
                       "jti" => SecureRandom.uuid })
  proof = signed(key, { "alg" => "ES256", "typ" => "dpop+jwt", "jwk" => jwk(key) },
                 { "htm" => "POST", "htu" => "#{MASKS}/token", "iat" => now, "jti" => SecureRandom.uuid })

  JSON.parse(Browser.new.post("#{MASKS}/token", headers: { "DPoP" => proof }, form: {
    grant_type: "client_credentials", client_assertion: assertion,
    client_assertion_type: "urn:ietf:params:oauth:client-assertion-type:jwt-bearer", **more
  }).body)
end

check "xixo enrolls a machine for acme, and its token is for acme's address alone" do
  minted = `bin/rails runner 'Tenant.switch(Tenant.find_by!(subdomain: "acme")) { |tenant| puts Resource::Machine::Enrollment.mint(tenant, name: "nas") }' 2>&1`.lines.last.to_s.strip
  key = OpenSSL::PKey::EC.generate("prime256v1")
  machine = JSON.parse(Browser.new.post("#{MASKS}/register", headers: { "Authorization" => "Bearer #{minted}" },
                                        json: { client_name: "nas", jwks: { keys: [ jwk(key).merge("kid" => "machine") ] } }).body)
  next [ minted[0, 200], machine ] if machine["client_id"].nil?

  held = machine_token(machine, key)
  next held.except("access_token") if held["access_token"].nil?

  inside = claims(held["access_token"])
  elsewhere = machine_token(machine, key, resource: tenant("globex", "/mcp"))

  (inside["aud"] == tenant("acme", "/mcp") && inside["org"].nil? && elsewhere["error"] == "invalid_target") ||
    [ inside.slice("aud", "org", "scope"), elsewhere.except("access_token") ]
end

APP_SCOPE = "openid profile email offline_access memberships xixo:catalog:read".freeze

def reach(held, key)
  JSON.parse(Browser.new.post("#{MASKS}/token", form: { grant_type: "refresh_token", refresh_token: held["refresh_token"],
                                                       client_id: @app["client_id"], resource: tenant(key, "/mcp") }).body)
end

check "an app signs in once at the front door's address and learns ada's tenants" do
  @app = JSON.parse(Browser.new.post("#{MASKS}/register", json: {
    client_name: "Shared run app", redirect_uris: [ AGENT_CALLBACK ], grant_types: %w[authorization_code refresh_token],
    token_endpoint_auth_method: "none", scope: APP_SCOPE
  }).body)
  told = JSON.parse(Browser.new.get("#{FRONT}/.well-known/xixo").body)
  verifier = SecureRandom.urlsafe_base64(48)
  query = URI.encode_www_form(
    response_type: "code", client_id: @app["client_id"], redirect_uri: AGENT_CALLBACK, scope: APP_SCOPE, resource: told["resource"],
    state: "shared", code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false), code_challenge_method: "S256"
  )
  answer, at = through_masks(ada, "#{MASKS}/authorize?#{query}")
  code = at.start_with?(AGENT_CALLBACK) ? URI.decode_www_form(URI(at).query.to_s).assoc("code")&.last : nil
  next [ answer.code, auth_data(answer)&.slice("prompt", "error"), at[0, 300] ] if code.nil?

  @front = JSON.parse(Browser.new.post("#{MASKS}/token", form: {
    grant_type: "authorization_code", code: code, redirect_uri: AGENT_CALLBACK, client_id: @app["client_id"], code_verifier: verifier
  }).body)
  next @front.except("access_token", "refresh_token") if @front["access_token"].nil?

  inside = claims(@front["access_token"])
  listed = JSON.parse(Browser.new.get("#{MASKS}/userinfo", headers: bearer(@front["access_token"])).body)

  (inside["aud"] == told["resource"] && inside["org"].nil? && Array(listed["orgs"]).map { |org| org["key"] } == [ "acme" ]) ||
    [ inside.slice("aud", "org"), listed.slice("orgs") ]
end

check "the app reaches acme with its refresh token alone, and reads acme's catalog" do
  @reached = reach(@front, "acme")
  next @reached.except("access_token", "refresh_token") if @reached["access_token"].nil?

  inside = claims(@reached["access_token"])
  answer = Browser.new.post(tenant("acme", "/graphql"), json: { query: "{ tenant { subdomain } }" }, headers: bearer(@reached["access_token"]))

  (inside["aud"] == tenant("acme", "/mcp") && inside.dig("org", "key") == "acme" &&
    JSON.parse(answer.body).dig("data", "tenant", "subdomain") == "acme") || [ inside.slice("aud", "org"), answer.code, answer.body[0, 200] ]
end

check "the app's front door token is nobody at acme" do
  answer = Browser.new.post(tenant("acme", "/graphql"), json: { query: "{ tenant { subdomain } }" }, headers: bearer(@front["access_token"]))

  %w[401 403].include?(answer.code) || [ answer.code, answer.body[0, 200] ]
end

check "the app cannot reach globex, where ada is not a member, and stays signed in" do
  refused = reach(@reached, "globex")
  again = reach(@reached, "acme")

  (refused["error"] == "invalid_target" && claims(again["access_token"].to_s).dig("org", "key") == "acme") ||
    [ refused.except("access_token", "refresh_token"), again.except("access_token", "refresh_token") ]
end

failed = RESULTS.reject { |_name, outcome| outcome == true }
puts "\n#{RESULTS.size - failed.size} of #{RESULTS.size} passed"
exit(failed.empty? ? 0 : 1)

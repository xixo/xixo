include Masks::Server
Tenant.declare!
tenant = Tenant.find_by!(subdomain: "pool")
tenant.update!(name: "xixo", accent_color: ENV.fetch("SHARED_BRAND"), background_color: ENV.fetch("SHARED_BRAND"))
Tenancy.switch(tenant) { TenantLogo.store!(tenant, Base64.strict_decode64(ENV.fetch("SHARED_LOGO"))) }
Tenancy.switch(tenant) do
  xixo = ENV.fetch("SHARED_SCOPES")
  standard = Scopes.join(Scopes::STANDARD)
  make = lambda do |nickname, scopes|
    Actor.find_by(nickname: nickname) || Actor.create!(nickname: nickname, email: "#{nickname}@shared.example.invalid", password: "shared-password-1!", scopes: scopes)
  end
  owner = make.call("owner", Scopes.join(Scopes::STANDARD + [ Scopes::HANDSHAKE, Scopes::MANAGE ]))
  ada = make.call("ada", "#{standard} offline_access #{xixo}")
  bob = make.call("bob", "#{standard} offline_access #{xixo}")
  make.call("cy", standard)
  acme = Organization.find_or_create_by!(key: "acme") { |o| o.name = "Acme" }
  globex = Organization.find_or_create_by!(key: "globex") { |o| o.name = "Globex" }
  acme.memberships.find_or_create_by!(actor: ada) { |m| m.role = "owner" }
  globex.memberships.find_or_create_by!(actor: bob) { |m| m.role = "owner" }
  globex.memberships.find_or_create_by!(actor: ada) { |m| m.role = "member"; m.pending = true }
  policy = tenant.sign_in_policy || SignInPolicy.default.tap(&:save!)
  policy.update!(signup: true, proof_of_work: 0, signup_scopes: "#{standard} offline_access #{xixo}")
  tenant.update!(sign_in_policy: policy)
  puts "seeded #{Actor.count} actors, #{Organization.count} organizations, registration #{tenant.dynamic_registration.inspect}"
end

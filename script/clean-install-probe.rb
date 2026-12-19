tenant = Tenant.sole

Tenant.switch(tenant) do
  found = Resource.shared.active.where(type: Resource::Defaults::ALL.map(&:key)).pluck(:type).sort
  expected = Resource::Defaults::ALL.map(&:key).sort
  expected -= %w[curl weather] if ENV["PROBE"] == "again"

  abort "Expected #{expected.join(', ')} to be attached for everyone, and found #{found.join(', ')}." if found != expected
  abort "Nothing is the default storage." if Resource.default_storage.nil?
  abort "#{Resource.default_storage.key} does not keep a file." unless Resource.placeable("text/plain", size: 10).exists?

  if ENV["PROBE"] == "first"
    Resource::Weather.sole.put_away
    Resource::Curl.sole.tap(&:put_away).delete!
  end
end

puts "#{tenant.subdomain} has what it should."

class RememberHowBigEachPlacedFileIs < ActiveRecord::Migration[8.1]
  def up
    each_tenant do
      execute <<~SQL.squish
        UPDATE feed_references SET size = (locator->>'size')::bigint
        WHERE size IS NULL AND locator->>'size' ~ '^[0-9]+$'
      SQL

      execute <<~SQL.squish
        UPDATE feed_references AS held SET size = octet_length(blob.bytes)
        FROM resource_blobs AS blob
        WHERE held.size IS NULL AND held.resource_id = blob.resource_id AND held.locator_key = blob.key
      SQL
    end
  end

  def down
  end

  private

    def each_tenant
      select_values("SELECT id FROM tenants").each do |tenant|
        execute "SELECT set_config('#{TenantIsolation::SETTING}', #{quote(tenant.to_s)}, true)"
        yield
      end
    ensure
      execute "SELECT set_config('#{TenantIsolation::SETTING}', '', true)"
    end
end

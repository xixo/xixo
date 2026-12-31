class LookAgainForUnmatchedAlbums < ActiveRecord::Migration[8.1]
  def up
    select_values("SELECT id FROM tenants").each do |tenant|
      execute "SELECT set_config('#{TenantIsolation::SETTING}', #{quote(tenant.to_s)}, true)"
      execute "UPDATE album_details SET looked_at = now() - interval '31 days' WHERE source_id IS NULL"
    end
  ensure
    execute "SELECT set_config('#{TenantIsolation::SETTING}', '', true)"
  end

  def down
  end
end

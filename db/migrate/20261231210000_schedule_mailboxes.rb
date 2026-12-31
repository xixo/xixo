class ScheduleMailboxes < ActiveRecord::Migration[8.1]
  def up
    select_values("SELECT id FROM tenants").each do |tenant|
      execute "SELECT set_config('#{TenantIsolation::SETTING}', #{quote(tenant.to_s)}, true)"
      execute <<~SQL.squish
        UPDATE resources SET sync_interval = #{Resource::Imap::SYNCED_EVERY.to_i}, next_sync_at = NOW() AT TIME ZONE 'UTC'
        WHERE type = 'imap' AND sync_interval IS NULL AND archived_at IS NULL
      SQL
    end
  ensure
    execute "SELECT set_config('#{TenantIsolation::SETTING}', '', true)"
  end

  def down
  end
end

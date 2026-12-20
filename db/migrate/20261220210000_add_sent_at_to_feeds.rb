class AddSentAtToFeeds < ActiveRecord::Migration[8.1]
  def up
    add_column :feeds, :sent_at, :datetime
    add_index :feeds, "tenant_id, COALESCE(sent_at, created_at), id", name: "index_feeds_on_tenant_id_and_dated"

    each_tenant do
      execute <<~SQL.squish
        UPDATE feeds SET sent_at = (latest.said)::timestamptz AT TIME ZONE 'UTC'
        FROM (
          SELECT DISTINCT ON (feed_id) feed_id, steps -> 'headers' -> 'result' ->> 'date' AS said
          FROM analyses WHERE status IN ('done', 'failed') AND steps ? 'headers'
          ORDER BY feed_id, id DESC
        ) AS latest
        WHERE feeds.id = latest.feed_id
          AND latest.said ~ '^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(\\.\\d+)?(Z|[+-]\\d{2}:\\d{2})$'
      SQL
    end
  end

  def down
    remove_column :feeds, :sent_at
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

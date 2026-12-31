class AddThreadIdsToFeeds < ActiveRecord::Migration[8.1]
  def up
    add_column :feeds, :thread_ids, :string, array: true
    add_index :feeds, :thread_ids, using: :gin
    add_index :analyses, [ :tenant_id, :feed_id ], where: "cause = 'ask'", name: "index_analyses_asked"

    each_tenant do
      execute <<~SQL.squish
        UPDATE feeds SET thread_ids = latest.ids
        FROM (
          SELECT DISTINCT ON (feed_id) feed_id, ARRAY(
            SELECT held.value #>> '{}'
            FROM jsonb_array_elements(steps -> 'thread' -> 'result' -> 'ids') WITH ORDINALITY AS held(value, place)
            WHERE jsonb_typeof(held.value) = 'string'
            ORDER BY held.place
            LIMIT #{Feed::THREAD_IDS}
          ) AS ids
          FROM analyses
          WHERE status IN ('done', 'failed') AND jsonb_typeof(steps -> 'thread' -> 'result' -> 'ids') = 'array'
          ORDER BY feed_id, id DESC
        ) AS latest
        WHERE feeds.id = latest.feed_id AND cardinality(latest.ids) > 0
      SQL
    end
  end

  def down
    remove_index :analyses, name: "index_analyses_asked", if_exists: true
    remove_column :feeds, :thread_ids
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

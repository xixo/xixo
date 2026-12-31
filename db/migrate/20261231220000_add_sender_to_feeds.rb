class AddSenderToFeeds < ActiveRecord::Migration[8.1]
  ADDRESS = "lower(left(COALESCE(substring(said.sent FROM '<([^>]+)>'), btrim(split_part(said.sent, ',', 1))), 900))".freeze
  NAME = "NULLIF(left(btrim(substring(said.sent FROM '^\"?([^\"<]*)\"?\\s*<'), ' \"'), 900), '')".freeze

  def up
    add_column :feeds, :sender, :string
    add_column :feeds, :sender_name, :string
    add_index :feeds, [ :tenant_id, :sender ], where: "sender IS NOT NULL"

    select_values("SELECT id FROM tenants").each do |tenant|
      execute "SELECT set_config('#{TenantIsolation::SETTING}', #{quote(tenant.to_s)}, true)"
      fill <<~SQL.squish
        SELECT DISTINCT ON (feed_id) feed_id, btrim(steps -> 'headers' -> 'result' ->> 'from') AS sent
        FROM analyses
        WHERE status IN ('done', 'failed') AND steps -> 'headers' -> 'result' ->> 'from' IS NOT NULL
        ORDER BY feed_id, id DESC
      SQL
      fill <<~SQL.squish
        SELECT DISTINCT ON (feed_id) feed_id, btrim(locator ->> 'from') AS sent
        FROM feed_references
        WHERE mime = 'message/rfc822' AND locator ->> 'from' IS NOT NULL
        ORDER BY feed_id, id
      SQL
    end
  ensure
    execute "SELECT set_config('#{TenantIsolation::SETTING}', '', true)"
  end

  def down
    remove_column :feeds, :sender_name
    remove_column :feeds, :sender
  end

  private

    def fill(said)
      execute <<~SQL.squish
        UPDATE feeds SET sender = #{ADDRESS}, sender_name = #{NAME}
        FROM (#{said}) AS said
        WHERE feeds.id = said.feed_id AND feeds.sender IS NULL AND said.sent <> ''
      SQL
    end
end

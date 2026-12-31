class AddBulkToFeeds < ActiveRecord::Migration[8.1]
  NO_REPLY = "^(no[-_.]?reply|do[-_.]?not[-_.]?reply|mailer-daemon|postmaster|notifications?|newsletter|news|alerts?|updates?|digest)([^a-z]|$)".freeze

  def up
    add_column :feeds, :bulk, :boolean

    select_values("SELECT id FROM tenants").each do |tenant|
      execute "SELECT set_config('#{TenantIsolation::SETTING}', #{quote(tenant.to_s)}, true)"
      execute <<~SQL.squish
        UPDATE feeds SET bulk = (feeds.sender ~* #{quote(NO_REPLY)} OR COALESCE(said.text ~* '\\munsubscribe\\M', false))
        FROM (
          SELECT mail.id AS feed_id,
                 (SELECT steps -> 'text' ->> 'result' FROM analyses
                  WHERE analyses.feed_id = mail.id AND analyses.status IN ('done', 'failed')
                  ORDER BY analyses.id DESC LIMIT 1) AS text
          FROM feeds AS mail WHERE mail.sender IS NOT NULL
        ) AS said
        WHERE feeds.id = said.feed_id
      SQL
    end
  ensure
    execute "SELECT set_config('#{TenantIsolation::SETTING}', '', true)"
  end

  def down
    remove_column :feeds, :bulk
  end
end

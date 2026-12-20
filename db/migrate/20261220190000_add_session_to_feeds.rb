class AddSessionToFeeds < ActiveRecord::Migration[8.1]
  def change
    add_column :feeds, :session, :string
    add_index :feeds, %i[tenant_id session], unique: true, where: "session IS NOT NULL"
  end
end

class CreatePlays < ActiveRecord::Migration[8.1]
  include TenantIsolation

  def up
    create_table :plays do |t|
      t.references :tenant, null: false, foreign_key: true, index: false
      t.string :subject, null: false
      t.string :key, null: false
      t.references :feed, foreign_key: { on_delete: :cascade }, index: false
      t.references :episode, foreign_key: { on_delete: :cascade }, index: false
      t.datetime :started_at, null: false
      t.float :seconds, null: false, default: 0
      t.boolean :finished, null: false, default: false
      t.timestamps

      t.index [ :tenant_id, :subject, :key ], unique: true
      t.index [ :tenant_id, :subject, :started_at ]
      t.index [ :tenant_id, :started_at ]
      t.index :feed_id
      t.index :episode_id
    end

    enable_row_level_security(:plays)
  end

  def down
    drop_table :plays
  end
end

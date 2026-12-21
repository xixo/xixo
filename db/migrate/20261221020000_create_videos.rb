class CreateVideos < ActiveRecord::Migration[8.1]
  include TenantIsolation

  def up
    create_table :videos do |t|
      t.references :tenant, null: false, foreign_key: true, index: false
      t.references :feed, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :kind, null: false
      t.string :name, null: false
      t.integer :year
      t.string :country
      t.integer :season
      t.integer :episode
      t.string :episode_title
      t.string :detail_key, null: false
      t.float :seconds
      t.timestamps

      t.index :feed_id, unique: true
      t.index [ :tenant_id, :detail_key ]
    end

    create_table :video_details do |t|
      t.references :tenant, null: false, foreign_key: true, index: false
      t.string :key, null: false
      t.string :kind, null: false
      t.string :source, null: false
      t.string :source_id
      t.string :title
      t.integer :year
      t.text :summary
      t.jsonb :genres, null: false, default: []
      t.jsonb :cast, null: false, default: []
      t.jsonb :directors, null: false, default: []
      t.integer :runtime
      t.jsonb :episodes, null: false, default: []
      t.binary :poster
      t.string :poster_type
      t.datetime :looked_at, null: false
      t.timestamps

      t.index [ :tenant_id, :key ], unique: true
    end

    enable_row_level_security(:videos)
    enable_row_level_security(:video_details)
  end

  def down
    drop_table :video_details
    drop_table :videos
  end
end

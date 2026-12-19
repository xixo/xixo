class CreatePodcasts < ActiveRecord::Migration[8.1]
  include TenantIsolation

  def up
    create_table :podcasts do |t|
      t.references :tenant, null: false, foreign_key: true, index: false
      t.text :url, null: false
      t.string :url_digest, null: false
      t.string :title, null: false
      t.string :author
      t.text :description
      t.string :website
      t.text :art_source
      t.binary :art
      t.datetime :art_at
      t.datetime :followed_at
      t.datetime :checked_at
      t.datetime :next_check_at
      t.string :error
      t.timestamps

      t.index [ :tenant_id, :url_digest ], unique: true
      t.index :next_check_at, where: "followed_at IS NOT NULL"
    end

    create_table :episodes do |t|
      t.references :tenant, null: false, foreign_key: true, index: false
      t.references :podcast, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :feed, foreign_key: { on_delete: :nullify }
      t.string :guid_digest, null: false
      t.string :title, null: false
      t.text :description
      t.text :audio_url, null: false
      t.string :mime
      t.float :seconds
      t.datetime :published_at
      t.datetime :requested_at
      t.string :error
      t.timestamps

      t.index [ :podcast_id, :guid_digest ], unique: true
      t.index [ :podcast_id, :published_at, :id ]
    end

    create_table :listens do |t|
      t.references :tenant, null: false, foreign_key: true, index: false
      t.references :episode, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :subject, null: false
      t.float :seconds, null: false, default: 0
      t.datetime :finished_at
      t.timestamps

      t.index [ :episode_id, :subject ], unique: true
    end

    enable_row_level_security(:podcasts)
    enable_row_level_security(:episodes)
    enable_row_level_security(:listens)
  end

  def down
    drop_table :listens
    drop_table :episodes
    drop_table :podcasts
  end
end

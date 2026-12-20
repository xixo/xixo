class ReadEpisodes < ActiveRecord::Migration[8.1]
  include TenantIsolation

  def up
    change_table :episodes, bulk: true do |t|
      t.text :transcript_url
      t.string :transcript_mime
      t.text :chapters_url
      t.jsonb :chapters, null: false, default: []
      t.jsonb :ads, null: false, default: []
      t.text :gist
      t.string :heard_by
      t.datetime :read_at
      t.datetime :read_tried_at
      t.integer :read_tries, null: false, default: 0
    end

    add_column :listens, :added_at, :datetime
    add_index :listens, [ :subject, :updated_at ]

    create_table :episode_moments do |t|
      t.references :tenant, null: false, foreign_key: true, index: false
      t.references :episode, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.float :at, null: false
      t.float :till, null: false
      t.text :words, null: false

      t.index [ :episode_id, :at ]
      t.index "to_tsvector('english'::regconfig, words)", using: :gin, name: "index_episode_moments_on_words"
    end

    enable_row_level_security(:episode_moments)
  end

  def down
    drop_table :episode_moments
    remove_column :listens, :added_at
    remove_index :listens, [ :subject, :updated_at ]
    change_table :episodes, bulk: true do |t|
      t.remove :transcript_url, :transcript_mime, :chapters_url, :chapters, :ads, :gist, :heard_by, :read_at, :read_tried_at, :read_tries
    end
  end
end

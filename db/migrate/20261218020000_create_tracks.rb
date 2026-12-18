class CreateTracks < ActiveRecord::Migration[8.1]
  include TenantIsolation

  def up
    create_table :tracks do |t|
      t.references :tenant, null: false, foreign_key: true, index: false
      t.references :feed, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.string :title, null: false
      t.string :artist
      t.string :album
      t.string :album_artist
      t.string :album_key
      t.integer :number
      t.integer :disc
      t.integer :year
      t.string :genre
      t.float :seconds
      t.timestamps

      t.index [ :tenant_id, :album_key, :disc, :number ]
    end

    enable_row_level_security(:tracks)
  end

  def down
    drop_table :tracks
  end
end

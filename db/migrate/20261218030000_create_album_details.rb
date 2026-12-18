class CreateAlbumDetails < ActiveRecord::Migration[8.1]
  include TenantIsolation

  def up
    create_table :album_details do |t|
      t.references :tenant, null: false, foreign_key: true, index: false
      t.string :album_key, null: false
      t.string :source, null: false
      t.string :source_id
      t.string :title
      t.string :artist
      t.integer :year
      t.jsonb :tracks, null: false, default: []
      t.binary :cover
      t.string :cover_type
      t.datetime :looked_at, null: false
      t.timestamps

      t.index [ :tenant_id, :album_key ], unique: true
    end

    enable_row_level_security(:album_details)
  end

  def down
    drop_table :album_details
  end
end

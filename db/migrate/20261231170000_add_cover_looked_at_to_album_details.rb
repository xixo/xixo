class AddCoverLookedAtToAlbumDetails < ActiveRecord::Migration[8.1]
  def change
    add_column :album_details, :cover_looked_at, :datetime
  end
end

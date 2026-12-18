class RefileTracksUnderFolderAlbums < ActiveRecord::Migration[8.1]
  def up
    RefileTracksJob.set(wait: 5.minutes).perform_later
  end

  def down
  end
end

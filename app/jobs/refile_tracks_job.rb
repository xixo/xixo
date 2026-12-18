class RefileTracksJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.find_each do |tenant|
      Tenant.switch(tenant) do
        Track.includes(feed: { references: :resource }).find_each { |track| Track.file!(track.feed) }
        AlbumDetail.where.not(album_key: Track.where.not(album_key: nil).select(:album_key)).delete_all
      end
    end
  end
end

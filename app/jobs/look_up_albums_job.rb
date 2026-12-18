class LookUpAlbumsJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.find_each do |tenant|
      Tenant.switch(tenant) do
        music = Resource.capable_of(:music).shared.first
        AlbumDetail.look_up!(music) if music
      end
    end
  end
end

class LookUpAlbumsJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.find_each do |tenant|
      Tenant.switch(tenant) do
        held = Resource.capable_of(:music).where(for_operators: false).order(:id).to_a
        everyones = held.find { |music| music.owner_subject.nil? }

        (everyones ? [ everyones ] : held.uniq(&:owner_subject)).each { |music| AlbumDetail.look_up!(music) }
      end
    end
  end
end

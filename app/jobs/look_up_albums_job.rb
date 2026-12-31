class LookUpAlbumsJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.every do
      held = Resource.capable_of(:music).where(for_operators: false).order(:id).to_a
      everyones = held.find { |music| music.owner_subject.nil? }

      (everyones ? [ everyones ] : held.uniq(&:owner_subject)).each do |music|
        AlbumDetail.look_up!(music)
        AlbumDetail.cover_up!(music)
      end
    end
  end
end

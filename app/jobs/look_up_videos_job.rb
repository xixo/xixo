class LookUpVideosJob < ApplicationJob
  queue_as :sync
  across_tenants!

  def perform
    Tenant.every do
      held = Resource.capable_of(:video).where(for_operators: false).order(:id).to_a
      everyones = held.find { |lookup| lookup.owner_subject.nil? }

      (everyones ? [ everyones ] : held.uniq(&:owner_subject)).each { |lookup| VideoDetail.look_up!(lookup) }
    end
  end
end

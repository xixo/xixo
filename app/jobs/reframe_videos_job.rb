class ReframeVideosJob < ApplicationJob
  queue_as :analysis
  across_tenants!

  BATCH = 10
  BUDGET = 4.minutes
  LONG = 1125
  EVERY = 600

  limits_concurrency to: 1, key: ->(*) { "reframe_videos" }, duration: 30.minutes

  def perform
    stop = BUDGET.from_now

    Tenant.every { sweep(stop) }
  end

  private

    def sweep(stop)
      Feed.where(id: stale).includes(:references).find_each do |feed|
        return if Time.current > stop

        reframe(feed) if ready?(feed)
      end
    end

    def stale
      Reference.in_role(Reference::FRAME)
               .where("(locator->>'at')::numeric > ? AND mod((locator->>'at')::numeric, ?) <> 0", LONG, EVERY)
               .group(:feed_id).order(Arel.sql("random()")).limit(BATCH).pluck(:feed_id)
    end

    def ready?(feed)
      original = feed.references.originals.first || feed.staged
      return false if original.nil? || original.try(:gone_at) || !Analyzer::Media.handles?(feed)

      folder = original.try(:resource)
      machines = folder.is_a?(Resource::Filesystem) ? [ folder.machine ].compact : Resource::Machine.pool
      machines.any? && machines.all? { |machine| machine.connected? && machine.try(:moments?) }
    end

    def reframe(feed)
      Analyzer::Media.new(feed).reframe!
    rescue Analyzer::Waiting, Analyzer::Failed => e
      Rails.logger.info("#{Current.tenant.subdomain} could not remake the frames of feed #{feed.id}: #{e.message.truncate(200)}")
    rescue StandardError => e
      Rails.error.report(e, handled: true, context: { feed_id: feed.id })
    end
end

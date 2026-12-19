class PlaceStagedJob < ApplicationJob
  queue_as :sync
  across_tenants!

  BUDGET = 45.seconds
  MOST_FAILURES = 3

  limits_concurrency to: 1, key: ->(*) { "place_staged" }, duration: 1.hour

  def perform
    Tenant.find_each { |tenant| Tenant.switch(tenant) { sweep } }
  end

  private

    def sweep
      stop = BUDGET.from_now
      failures = 0

      waiting.pluck(:id).shuffle.each do |id|
        break if Time.current > stop || failures >= MOST_FAILURES

        feed = waiting.find_by(id: id)
        failures += 1 unless feed.nil? || placed(feed)
      end
    end

    def waiting
      staged = ActiveStorage::Attachment.where(name: "upload", record_type: "Feed").select(:record_id)

      Feed.files.where(id: staged).where.not(id: Analysis.where(status: "running").select(:feed_id))
    end

    def placed(feed)
      reference = Placement.new(feed, analysis: feed.analyses.last).now!
      SearchIndex.index(feed.reload)
      reference&.settle!
      true
    rescue Placement::Nowhere
      true
    rescue StandardError => e
      Rails.logger.warn("#{Current.tenant.subdomain} could not place feed #{feed.id}: #{e.class}: #{e.message.truncate(200)}")
      Rails.error.report(e, handled: true, context: { feed_id: feed.id, names: -> { feed.names_held } })
      false
    end
end

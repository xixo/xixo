class KeepMailJob < ApplicationJob
  queue_as :sync
  across_tenants!

  BUDGET = 45.seconds
  MOST_FAILURES = 3
  LOOKED_AT = 500

  limits_concurrency to: 1, key: ->(*) { "keep_mail" }, duration: 1.hour

  def perform
    Tenant.find_each { |tenant| Tenant.switch(tenant) { sweep } }
  end

  private

    def sweep
      stop = BUDGET.from_now
      failures = 0

      MailCopy.owed.limit(LOOKED_AT).pluck(:id).shuffle.each do |id|
        break if Time.current > stop || failures >= MOST_FAILURES

        reference = MailCopy.owed.find_by(id: id)
        failures += 1 unless reference.nil? || kept(reference)
      end
    end

    def kept(reference)
      copy = MailCopy.new(reference).keep!
      SearchIndex.index(reference.feed.reload) if copy
      true
    rescue StandardError => e
      Rails.logger.warn("#{Current.tenant.subdomain} could not keep a copy of feed #{reference.feed_id}: #{e.class}: #{e.message.truncate(200)}")
      Rails.error.report(e, handled: true, context: { feed_id: reference.feed_id }) unless e.is_a?(Resource::Failed)
      false
    end
end

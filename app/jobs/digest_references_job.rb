class DigestReferencesJob < ApplicationJob
  queue_as :sync
  across_tenants!

  BATCH = 20
  BUDGET = 45.seconds

  limits_concurrency to: 1, key: ->(*) { "digest_references" }, duration: 10.minutes

  def perform
    Tenant.find_each { |tenant| Tenant.switch(tenant) { sweep } }
  end

  private

    def sweep
      stop = BUDGET.from_now
      passed = []

      loop do
        batch = waiting.where.not(id: passed).limit(BATCH).to_a
        break if batch.empty?

        batch.each do |reference|
          return if Time.current > stop

          passed << reference.id unless fingerprint(reference)
        end
      end
    end

    def waiting
      Reference.originals.where(digest: nil, gone_at: nil, resource: Resource.active).order(:updated_at, :id)
    end

    def fingerprint(reference)
      return false unless reference.fingerprint!

      reference.reconsider!
      reference.settle!
      true
    rescue StandardError => e
      Reference.where(id: reference.id).update_all(updated_at: Time.current)
      Rails.logger.warn("#{Current.tenant.subdomain} could not fingerprint reference #{reference.id}: #{e.class}: #{e.message.truncate(200)}")
      Rails.error.report(e, handled: true, context: { feed_id: reference.feed_id, names: -> { reference.feed.names_held } })
      false
    end
end

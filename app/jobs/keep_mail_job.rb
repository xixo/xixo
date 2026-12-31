class KeepMailJob < ApplicationJob
  queue_as :sync
  across_tenants!

  BUDGET = 45.seconds
  LOOKED_AT = 500

  limits_concurrency to: 1, key: ->(*) { "keep_mail" }, duration: 1.hour

  def perform
    Tenant.every { sweep }
  end

  private

    def sweep
      stop = BUDGET.from_now

      MailCopy.owed.limit(LOOKED_AT).pluck(:id, :resource_id).shuffle.group_by(&:last).each do |held, rows|
        mailbox = Resource::Imap.find(held)
        next unless MailCopy.room?(mailbox)

        mailbox.session do
          rows.each do |id, _|
            break if Time.current > stop

            reference = MailCopy.owed.find_by(id: id)
            break unless reference.nil? || kept(reference, mailbox)
          end
        end
      rescue Resource::Failed => e
        Rails.logger.warn("#{Current.tenant.subdomain} could not reach #{mailbox.key} to keep its mail: #{e.message.truncate(200)}")
      end
    end

    def kept(reference, mailbox)
      copy = MailCopy.new(reference, mailbox: mailbox).keep!
      SearchIndex.index(reference.feed.reload) if copy
      copy.present?
    rescue StandardError => e
      Rails.logger.warn("#{Current.tenant.subdomain} could not keep a copy of feed #{reference.feed_id}: #{e.class}: #{e.message.truncate(200)}")
      Rails.error.report(e, handled: true, context: { feed_id: reference.feed_id }) unless e.is_a?(Resource::Failed)
      false
    end
end

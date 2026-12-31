class Sender
  MOST = 200
  LATEST = "MAX(#{Page::DATED})".freeze

  attr_reader :address, :name, :messages, :latest_at

  def self.heard_by(grant, limit: MOST)
    mail = Feed.readable_by(grant).where.not(sender: nil).where(parent_id: nil)
    held = mail.group(:sender).reorder(Arel.sql("#{LATEST} DESC")).limit(limit.to_i.clamp(1, MOST))
               .pluck(:sender, Arel.sql("COUNT(*)"), Arel.sql(LATEST))
    names = mail.where(sender: held.map(&:first)).where.not(sender_name: nil)
                .reorder(:sender, Arel.sql("#{Page::DATED} DESC"))
                .pluck(Arel.sql("DISTINCT ON (feeds.sender) feeds.sender"), :sender_name).to_h

    held.map { |address, messages, latest| new(address, names[address], messages, latest) }
  end

  def initialize(address, name, messages, latest_at)
    @address = address
    @name = name
    @messages = messages
    @latest_at = latest_at
  end
end

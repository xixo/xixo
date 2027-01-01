class Sender
  MOST = 200
  LATEST = "MAX(#{Page::DATED})".freeze
  NAME = "(ARRAY_AGG(feeds.sender_name ORDER BY #{Page::DATED} DESC) FILTER (WHERE feeds.sender_name IS NOT NULL))[1]".freeze

  attr_reader :address, :name, :messages, :latest_at

  def self.heard_by(grant, limit: MOST)
    Feed.readable_by(grant).where.not(sender: nil).where(parent_id: nil)
        .group(:sender).reorder(Arel.sql("#{LATEST} DESC")).limit(limit.to_i.clamp(1, MOST))
        .pluck(:sender, Arel.sql(NAME), Arel.sql("COUNT(*)"), Arel.sql(LATEST))
        .map { |held| new(*held) }
  end

  def initialize(address, name, messages, latest_at)
    @address = address
    @name = name
    @messages = messages
    @latest_at = latest_at
  end
end

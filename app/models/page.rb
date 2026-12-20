class Page
  DEFAULT = 50
  MAX = 200

  attr_reader :nodes, :has_more

  ORDERS = %w[newest oldest].freeze

  DATED = "COALESCE(feeds.sent_at, feeds.created_at)".freeze

  def self.of(scope, after: nil, limit: nil, order: nil, dated: false)
    size = (limit || DEFAULT).to_i.clamp(1, MAX)
    counted = scope.except(:includes, :preload, :eager_load, :order)
    oldest = order.to_s == "oldest"
    scope = dated ? by_date(scope, after, oldest) : by_id(scope, after, oldest)

    rows = scope.limit(size + 1).to_a
    shown = rows.first(size)
    cursor = dated && rows.size > size ? date_cursor(shown.last) : nil

    new(shown, rows.size > size, cursor, -> { after.blank? && rows.size <= size ? rows.size : counted.count })
  end

  def self.by_id(scope, after, oldest)
    scope = scope.reorder(id: oldest ? :asc : :desc)
    after.present? ? scope.where(id: oldest ? (after.to_i + 1).. : ...after.to_i) : scope
  end

  def self.by_date(scope, after, oldest)
    way = oldest ? "ASC" : "DESC"
    scope = scope.reorder(Arel.sql("#{DATED} #{way}, feeds.id #{way}"))
    at, id = after.to_s.split("|", 2)
    moment = at.present? && Time.zone.parse(at)
    return scope unless moment && id.to_s.match?(/\A\d+\z/)

    scope.where("(#{DATED}, feeds.id) #{oldest ? '>' : '<'} (?, ?)", moment, id.to_i)
  rescue ArgumentError
    scope
  end

  def self.date_cursor(node)
    "#{(node[:sent_at] || node.created_at).utc.iso8601(6)}|#{node.id}"
  end

  def self.at(nodes, from:, total:)
    reached = from + nodes.length

    new(nodes, reached < total, reached.to_s, total)
  end

  def initialize(nodes, has_more, cursor = nil, total = nil)
    @nodes = nodes
    @has_more = has_more
    @cursor = cursor
    @total = total
  end

  def total
    @total = @total.call if @total.respond_to?(:call)
    @total
  end

  def next_cursor
    return nil unless has_more

    @cursor || nodes.last&.id&.to_s
  end
end

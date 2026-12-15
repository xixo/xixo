class TodoList < ApplicationRecord
  include TenantScoped

  MOST_TITLE = 100
  INBOX = "To do".freeze
  MAKERS = %w[person xixo].freeze
  MEANT = [
    /\bto[- ]?dos?\b/i,
    /\btasks?\b/i,
    /\b(?:have|need|got) to do\b/i,
    /\bremind me\b/i,
    /\b(?:check|cross|tick) (?:[\w'-]+ ){0,3}off\b/i,
    /\bmy (?:[\w'-]+ ){0,3}lists?\b/i,
    /\b(?:to|on|onto|from|off|in) (?:my|the|our) (?:[\w'-]+ ){0,3}lists?\b/i,
    /\b(?:to|on|onto|from|off) (?:[\w'-]+ ){0,3}lists?\b/i
  ].freeze

  has_many :todos, -> { order(:position, :id) }, dependent: :delete_all, inverse_of: :todo_list

  validates :title, presence: true, length: { maximum: MOST_TITLE }
  validates :made_by, inclusion: { in: MAKERS }

  normalizes :title, with: ->(title) { title.to_s.squish }

  scope :visible_to, ->(grant) { seen_by(grant&.speaks_for) }
  scope :seen_by, lambda { |subject|
    next where(readers: nil) if subject.blank?

    where(readers: nil).or(where("todo_lists.readers @> ARRAY[?]::varchar[]", subject))
  }
  scope :in_order, -> { order(inbox: :desc, title: :asc, id: :asc) }

  def self.for(grant)
    { readers: grant&.speaks_for.presence && [ grant.speaks_for ] }
  end

  def self.inbox!(readers:)
    held = where(inbox: true)
    held = readers.nil? ? held.where(readers: nil) : held.where("todo_lists.readers = ARRAY[?]::varchar[]", readers)

    held.first || create!(title: INBOX, inbox: true, readers: readers, made_by: "xixo")
  end

  def self.named!(title, grant:)
    named = title.to_s.squish
    raise ArgumentError, "a list needs a title" if named.empty?

    visible_to(grant).where("lower(title) = ?", named.downcase).first ||
      create!(title: named == named.downcase ? named.upcase_first : named, **self.for(grant))
  end

  def self.meant?(question, grant:)
    asked = question.to_s
    return true if MEANT.any? { |pattern| pattern.match?(asked) }

    visible_to(grant).where(inbox: false).pluck(:title).any? do |title|
      /\b(?:to|on|onto|from|off|in) (?:[\w'-]+ )?#{Regexp.escape(title)}\b/i.match?(asked)
    end
  end

  def open = todos.where(done_at: nil)

  def add!(text, due: nil, feed: nil, made_by: "person")
    todos.create!(text: text, due_on: due, feed: feed, made_by: made_by,
                  position: (todos.maximum(:position) || 0) + 1)
  end
end

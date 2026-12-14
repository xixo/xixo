class Todo < ApplicationRecord
  include TenantScoped

  MOST_TEXT = 500

  belongs_to :todo_list
  belongs_to :feed, optional: true

  validates :text, presence: true, length: { maximum: MOST_TEXT }
  validates :made_by, inclusion: { in: TodoList::MAKERS }
  validates :done_by, inclusion: { in: TodoList::MAKERS }, allow_nil: true

  normalizes :text, with: ->(text) { text.to_s.squish }

  scope :visible_to, ->(grant) { where(todo_list_id: TodoList.visible_to(grant).select(:id)) }
  scope :open, -> { where(done_at: nil) }
  scope :in_order, -> { order(Arel.sql("todos.done_at IS NOT NULL"), :position, :id) }

  def done? = done_at.present?

  def check!(by: "person")
    update!(done_at: done_at || Time.current, done_by: done? ? done_by : by)
  end

  def uncheck!
    update!(done_at: nil, done_by: nil)
  end

  def move!(list)
    return if list.id == todo_list_id

    update!(todo_list: list, position: (list.todos.maximum(:position) || 0) + 1)
  end

  def source_for(grant)
    feed if feed && Feed.readable_by(grant).exists?(id: feed.id)
  end

  def self.due(value)
    return nil if value.blank?

    Date.iso8601(value.to_s)
  rescue Date::Error
    raise ArgumentError, "#{value} is not a date. Write it as YYYY-MM-DD"
  end
end

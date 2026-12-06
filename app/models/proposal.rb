class Proposal < ApplicationRecord
  include TenantScoped

  STATUSES = %w[proposed approved declined moving done failed].freeze
  OPEN = "proposed".freeze
  MOST_REASON = 500

  belongs_to :space, class_name: "Resource"
  belongs_to :feed
  belongs_to :analysis, optional: true
  belongs_to :run, optional: true
  belongs_to :from_resource, class_name: "Resource", optional: true

  validates :status, inclusion: { in: STATUSES }
  validates :reason, presence: true, length: { maximum: MOST_REASON }
  validate :the_space_is_one, :the_file_lives_elsewhere, :the_file_lives_on_another_machine, on: :create

  scope :open, -> { where(status: OPEN) }
  scope :newest_first, -> { reorder(id: :desc) }
  scope :visible_to, ->(grant) { where(feed_id: Feed.readable_by(grant).select(:id)) }

  CHARTER = "charter".freeze

  def self.propose!(space:, feed:, into:, reason:, analysis: nil)
    original = feed.references.originals.where(gone_at: nil).first
    held = open.find_or_initialize_by(space: space, feed: feed)
    held.assign_attributes(into: into.to_s, reason: reason.to_s.squish.truncate(MOST_REASON), analysis: analysis,
                           from_resource: original&.resource, from_path: original&.locator_key,
                           size: original&.locator.to_h["size"])
    held.save!
    held
  end

  def self.moved_by(analysis)
    where(analysis: analysis).where.not(status: [ OPEN, "declined" ])
  end

  def open? = status == OPEN

  def approve!(grant, by: nil)
    raise Resource::Refused, "proposal #{id} was already #{status}" unless open?

    started = Move.start!(grant: grant, destination: space, into: into.presence, feeds: { "id" => [ feed_id.to_s ] })
    update!(status: "moving", run: started, decided_by: by || grant&.speaks_for, decided_at: Time.current)
    self
  end

  def decline!(grant)
    raise Resource::Refused, "proposal #{id} was already #{status}" unless open?

    update!(status: "declined", decided_by: grant&.speaks_for, decided_at: Time.current)
    self
  end

  def settle!
    return self unless status == "moving" && run

    case run.status
    when "done" then update!(status: Move.where(run_id: run_id, feed_id: feed_id).where.not(status: "done").exists? ? "failed" : "done")
    when "failed", "cancelled" then update!(status: "failed")
    end

    self
  end

  private

    def the_space_is_one
      errors.add(:space, "is not a folder a machine gave to xixo") unless space.is_a?(Resource::Filesystem) && space.space?
    end

    def the_file_lives_elsewhere
      return if feed.nil? || space.nil?

      errors.add(:feed, "already lives in #{space.key}") if feed.references.originals.where(gone_at: nil, resource_id: space_id).exists?
    end

    def the_file_lives_on_another_machine
      return if from_resource.nil? || space.nil? || from_resource.via_id != space.via_id

      errors.add(:feed, "lives on #{space.machine&.key || 'the same machine'} already, and a move carries files from one machine to another")
    end
end

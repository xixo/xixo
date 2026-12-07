class Proposal < ApplicationRecord
  include TenantScoped

  STATUSES = %w[proposed approved declined moving done failed returning returned].freeze
  UNDO_WITHIN = 30.days
  KINDS = %w[move copy remove].freeze
  MOVE = "move".freeze
  COPY = "copy".freeze
  REMOVE = "remove".freeze
  OPEN = "proposed".freeze
  MOST_REASON = 500

  belongs_to :space, class_name: "Resource"
  belongs_to :feed
  belongs_to :analysis, optional: true
  belongs_to :run, optional: true
  belongs_to :undo_run, class_name: "Run", optional: true
  belongs_to :from_resource, class_name: "Resource", optional: true

  validates :status, inclusion: { in: STATUSES }
  validates :kind, inclusion: { in: KINDS }
  validates :reason, presence: true, length: { maximum: MOST_REASON }
  validate :the_space_is_one, :the_file_can_move, :the_file_goes_somewhere_new, :the_copy_is_new, on: :create

  scope :open, -> { where(status: OPEN) }
  scope :newest_first, -> { reorder(id: :desc) }
  scope :visible_to, ->(grant) { where(feed_id: Feed.readable_by(grant).select(:id)) }

  CHARTER = "charter".freeze

  def self.propose!(space:, feed:, into:, reason:, analysis: nil, sure: false)
    living = feed.references.originals.where(gone_at: nil)
    inside = living.find_by(resource_id: space.id)
    original = living.where.not(resource_id: space.id).first || inside
    copy = copied_from?(space, original&.resource)
    twin = twin_of(space, original) || (inside if copy)
    held = open.find_or_initialize_by(space: space, feed: feed)
    held.assign_attributes(kind: copy ? COPY : (twin ? REMOVE : MOVE), into: twin ? "" : placed(space, into, feed),
                           twin_path: twin&.locator_key, reason: reason.to_s.squish.truncate(MOST_REASON), analysis: analysis,
                           from_resource: original&.resource, from_path: original&.locator_key,
                           size: original&.locator.to_h["size"], sure: sure == true && !twin)
    held.save!
    held
  end

  def self.copied_from?(space, folder)
    folder.present? && folder.id != space.id && folder.is_a?(Resource::Filesystem) && !folder.writable?
  end

  def self.landing(into, path)
    [ into.to_s.presence, File.basename(path.to_s) ].compact.join("/")
  end

  def self.placed(space, into, feed)
    schedule = space.charter&.schedule
    schedule ? schedule.placed(into, feed) : into.to_s
  end

  def self.twin_of(space, original)
    return nil if original.nil? || original.digest.blank? || original.digest == Fingerprint::EMPTY

    Reference.originals.where(resource_id: space.id, gone_at: nil, digest: original.digest).where.not(id: original.id)
             .order(:id).first
  end

  def self.moved_by(analysis)
    where(analysis: analysis).where.not(status: [ OPEN, "declined" ])
  end

  def open? = status == OPEN

  def twin? = kind == REMOVE

  def copy? = kind == COPY

  def within? = from_resource_id.present? && from_resource_id == space_id

  def approve!(grant, by: nil)
    raise Resource::Refused, "proposal #{id} was already #{status}" unless open?
    return removed!(grant, by) if twin?

    started = Move.start!(grant: grant, destination: space, into: into.presence, feeds: { "id" => [ feed_id.to_s ] },
                          from: from_resource, keep: copy?)
    update!(status: "moving", run: started, decided_by: by || grant&.speaks_for, decided_at: Time.current)
    self
  end

  def decline!(grant)
    raise Resource::Refused, "proposal #{id} was already #{status}" unless open?

    update!(status: "declined", decided_by: grant&.speaks_for, decided_at: Time.current)
    self
  end

  def undo_until
    decided_at && decided_at + UNDO_WITHIN
  end

  def undoable?
    !twin? && status == "done" && undo_until.present? && undo_until.future? && from_resource.present? &&
      from_path.present? && lives_in_space?
  end

  def undo!(grant)
    raise Resource::Refused, "proposal #{id} is #{status}, and only a finished move goes back" unless !twin? && status == "done"
    raise Resource::Refused, "#{from_path} moved more than 30 days ago, so it stays in #{space.key}" unless undo_until&.future?
    raise Resource::Refused, "#{from_path} no longer lives in #{space.key}" unless lives_in_space?
    raise Resource::Refused, "the folder #{from_path} came from is gone" if from_resource.nil? || from_path.blank?
    return uncopied!(grant) if copy?

    folder = File.dirname(from_path)
    started = Move.start!(grant: grant, destination: from_resource, into: folder == "." ? nil : folder,
                          feeds: { "id" => [ feed_id.to_s ] }, from: space)
    update!(status: "returning", undo_run: started, undo_error: nil)
    self
  end

  def settle!
    return settled_return! if status == "returning" && undo_run
    return self unless status == "moving" && run

    case run.status
    when "done" then update!(status: Move.where(run_id: run_id, feed_id: feed_id).where.not(status: "done").exists? ? "failed" : "done")
    when "failed", "cancelled" then update!(status: "failed")
    end

    self
  end

  private

    def lives_in_space?
      feed.references.originals.where(gone_at: nil, resource_id: space_id).exists?
    end

    def settled_return!
      moves = Move.where(run_id: undo_run_id, feed_id: feed_id)
      failed = moves.where.not(status: "done").first

      case undo_run.status
      when "done"
        failed ? update!(status: "done", undo_error: failed.error.presence || "the move back did not finish") : update!(status: "returned", undone_at: Time.current)
      when "failed", "cancelled"
        update!(status: "done", undo_error: failed&.error.presence || "the move back #{undo_run.status == 'failed' ? 'failed' : 'was cancelled'}")
      end

      self
    end

    def uncopied!(grant)
      Move.movable!(space, grant)
      made = Move.find_by(run_id: run_id, feed_id: feed_id, status: "done")
      copy = made && Reference.originals.find_by(resource_id: space_id, locator_key: made.target, gone_at: nil)
      raise Resource::Refused, "the copy of #{from_path} no longer lives in #{space.key}" if copy.nil?

      space.removed!(copy.locator_key, sha256: made.sha256, size: made.size, prune: true)
      copy.update_columns(gone_at: Time.current)
      update!(status: "returned", undone_at: Time.current, undo_error: nil)
      self
    rescue Resource::Failed => e
      raise Resource::Refused, "the copy of #{from_path} stays in #{space.key}: #{e.message}"
    end

    def removed!(grant, by)
      Move.movable!(from_resource, grant)
      copy = Reference.originals.find_by(resource_id: from_resource_id, locator_key: from_path, gone_at: nil)
      raise Resource::Refused, "#{from_path} is gone from #{from_resource.key} already" if copy.nil?

      unless Proposal.twin_of(space, copy)&.locator_key == twin_path
        raise Resource::Refused, "#{space.key} no longer holds the same bytes at #{twin_path}, so #{from_path} stays"
      end

      from_resource.removed!(from_path, sha256: copy.digest, size: copy.locator.to_h["size"] || size)
      copy.update_columns(gone_at: Time.current)
      update!(status: "done", decided_by: by || grant&.speaks_for, decided_at: Time.current)
      self
    rescue Resource::Failed => e
      raise Resource::Refused, "#{from_path} stays on #{from_resource.key}: #{e.message}"
    end

    def the_copy_is_new
      return unless copy? && twin_path.present?

      errors.add(:feed, "already has a copy at #{twin_path} in #{space.key}")
    end

    def the_space_is_one
      errors.add(:space, "is not a folder a machine gave to xixo") unless space.is_a?(Resource::Filesystem) && space.space?
    end

    def the_file_can_move
      return if feed.nil? || from_resource.present?

      errors.add(:feed, "has no original in a folder xixo can move it from")
    end

    def the_file_goes_somewhere_new
      return if twin? || !within? || Proposal.landing(into, from_path) != from_path

      errors.add(:feed, "already lives at #{from_path} in #{space.key}")
    end
end

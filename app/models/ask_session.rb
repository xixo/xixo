class AskSession
  HOSTED = "hosted".freeze
  STEP = "session".freeze
  MOST_QUESTION = 10_000
  MOST_SAID = 40_000
  UUID = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/

  attr_reader :machine, :program, :id, :folder

  def self.of(feed)
    program, machine, id = feed.session.to_s.split(":")
    machine = Resource::Machine.active.find_by(id: machine) if id

    return if machine.nil?

    last = feed.analyses.where(cause: "ask").last
    new(machine, program, id, folder: last&.step_result(STEP).to_h["folder"])
  end

  def self.told(machine, said)
    program, id, turn, question, answer = said.values_at("tool", "session", "turn", "question", "said")
    return unless machine.asker && machine.programs.include?(program)
    return unless [ id, turn ].all? { |held| held.is_a?(String) && held.match?(UUID) }
    return unless [ question, answer ].all? { |held| held.is_a?(String) && held.present? }

    folder = said["folder"]
    return if folder && !machine.dev_folders.include?(folder)

    new(machine, program, id, folder: folder).keep!(turn, question.first(MOST_QUESTION), answer.first(MOST_SAID))
  end

  def initialize(machine, program, id, folder: nil)
    @folder = folder
    @machine = machine
    @program = program
    @id = id
  end

  def keep!(turn, question, said)
    machine.with_lock do
      held = feed || opened(question)
      pass = held.analyses.where(cause: "ask").detect { |analysis| analysis.step_result(STEP).to_h["turn"] == turn }
      next held if pass&.step_result("text") == said

      pass ||= held.analyses.create!(cause: "ask", status: "running", question: question, requested_by: machine.asker, started_at: Time.current)
      written(pass, held, turn, said)
      pass.finished!
      ConcludeAskJob.perform_later(held.id, pass.id)
      held
    end
  end

  def feed
    Feed.find_by(session: key)
  end

  private

    def key
      [ program, machine.id, id ].join(":")
    end

    def opened(question)
      Feed.create!(type: Feed::NOTE, origin: "feed", session: key, readers: [ machine.asker ],
                   key: question.squish.truncate(Feed::MAX_KEY))
    end

    def written(pass, held, turn, said)
      drew_on = Feed.readable_to(machine.asker).where(id: Citation.ids(said)).where.not(id: held.id).to_a
      drew_on.each { |other| held.connect!(other) }

      { STEP => { "turn" => turn, "folder" => folder }.compact, "answer" => { "said" => said, "reason" => HOSTED }, "text" => said,
        "drew_on" => drew_on.map(&:id) }.each do |name, result|
        now = Time.current.iso8601(3)
        pass.write_step!(name, { "started_at" => now, "finished_at" => now, "result" => result })
      end
    end
end

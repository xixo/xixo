class ExplainProblemJob < ApplicationJob
  queue_as :sync
  limits_concurrency to: 1, key: "explain_problem", on_conflict: :discard

  def perform(id)
    Problem.unexplained.find_by(id: id)&.explain!
  rescue Resource::Failed, Resource::Unusable => e
    Rails.logger.warn("xixo could not explain problem #{id}: #{e.class}: #{e.message.truncate(200)}")
  end
end

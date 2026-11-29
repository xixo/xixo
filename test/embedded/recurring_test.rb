require_relative "test_helper"

class RecurringTest < EmbeddedTest
  test "masks' maintenance jobs are scheduled on a queue a worker reads, and xixo keeps pruning its own queue" do
    tasks = Rails.application.config_for(:recurring, env: "production")
    scheduled = tasks.values.filter_map { |task| task[:class] }

    served = ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/queue.yml"))
      .fetch("production").fetch("workers")
      .select { |worker| worker["processes"].to_i.positive? }
      .flat_map { |worker| Array(worker["queues"]) }

    Masks::Server::Recurring.job_classes.each do |job|
      if job == "Masks::Server::PruneQueueJob"
        assert_not_includes scheduled, job
      else
        assert_includes scheduled, job
      end
    end

    assert tasks.key?(:clear_solid_queue_finished_jobs)

    tasks.each { |key, task| assert_includes served, task.fetch(:queue, "solid_queue_recurring").to_s, key }
  end
end

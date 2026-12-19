class CollectProblemsJob < ApplicationJob
  queue_as :sync
  across_tenants!
  limits_concurrency to: 1, key: "collect_problems", on_conflict: :discard

  def perform
    ProblemReport.take!.group_by { |entry| entry.held["tenant_id"] }.each { |id, entries| keep(id, entries) }

    Tenant.find_each do |tenant|
      Tenant.switch(tenant) do
        Problem.tidy!
        Problem.unexplained.order(:id).limit(1).each { |problem| ExplainProblemJob.perform_later(problem.id) }
      end
    end
  end

  private

    def keep(id, entries)
      tenant = id ? Tenant.find_by(id: id) : Tenant.lone
      return entries.each { |entry| drop(entry) } if tenant.nil?

      Tenant.switch(tenant) do
        entries.each do |entry|
          Problem.caught!(entry.held["app"] ? AppReport.settled(entry.held) : entry.held)
          entry.file.delete
        end
      end
    end

    def drop(entry)
      Rails.logger.warn("xixo caught #{entry.held['error_class']} at #{entry.held['place']} outside any tenant")
      entry.file.delete
    end
end

class OrganizeArrivalsJob < ApplicationJob
  queue_as :analysis

  def perform(schedule_id)
    schedule = Schedule.find_by(id: schedule_id)
    return if schedule.nil? || !schedule.feed&.charter?

    if schedule.feed.analyses.open.exists?
      self.class.set(wait: Schedule::ARRIVAL_WAIT).perform_later(schedule_id)
      return
    end

    ids = schedule.take_arrivals!
    schedule.run_for_arrivals!(ids) if ids.any?
    self.class.set(wait: Schedule::ARRIVAL_WAIT).perform_later(schedule_id) if schedule.reload.arrivals_pending?
  end
end

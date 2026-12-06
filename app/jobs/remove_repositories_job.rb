class RemoveRepositoriesJob < ApplicationJob
  queue_as :sync

  limits_concurrency to: 1, key: ->(machine_id) { "remove-repositories/#{machine_id}" }, duration: 10.minutes

  def perform(machine_id)
    machine = Resource::Machine.active.find_by(id: machine_id)
    return if machine.nil? || machine.owed_removals.empty?

    machine.settle_removals!
  end
end

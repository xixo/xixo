class ProveMachineJob < ApplicationJob
  queue_as :analysis

  def perform(machine_id, attempt = 1)
    machine = Resource::Machine.active.find_by(id: machine_id)
    return if machine.nil? || !machine.connected? || !Resource::Machine::Proof.due?(machine)

    Resource::Machine::Proof.prove!(machine)
    return if machine.proven? || attempt >= Resource::Machine::Proof::ATTEMPTS

    self.class.set(wait: Resource::Machine::Proof::AGAIN_IN).perform_later(machine_id, attempt + 1)
  end
end

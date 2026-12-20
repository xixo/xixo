class Resource
  class Machine
    module Asks
      extend ActiveSupport::Concern

      PROGRAMS = %w[claude codex].freeze
      SCOPES = %w[xixo:catalog:read xixo:resources:command].freeze
      FOLDER = %r{\A/[^[:cntrl:]]{0,1000}\z}
      MOST_FOLDERS = 20
      TURN_ON_DEV = '"$HOME/Library/Application Support/xixo-link/releases/current/xixo-link" ask dev FOLDER'.freeze
      TURN_ON = '"$HOME/Library/Application Support/xixo-link/releases/current/xixo-link" ask on'.freeze
      TICKET_LASTS = 3.minutes

      Ticket = Data.define(:machine, :program, :folder)

      class_methods do
        def asked_by(grant)
          active.order(:id).select { |machine| machine.asked_by?(grant) && machine.programs.any? }
        end

        def admitted(ticket, tenant:, grant:)
          subject = grant.subject
          held = tickets.verified(ticket.to_s, purpose: tenant.subdomain).to_h
          return nil unless held["subject"].present? && held["subject"] == subject

          machine = active.find_by(id: held["machine"])
          return nil unless machine&.asks?(held["program"], subject)
          return nil if held["folder"] && !machine.dev?(held["folder"], grant)

          Ticket.new(machine: machine, program: held["program"], folder: held["folder"])
        end

        def tickets
          Rails.application.message_verifier("ask")
        end
      end

      def programs
        Array(machine.dig("asks", "found")) & PROGRAMS
      end

      def dev_folders
        asks_on? ? Array(machine.dig("asks", "dev")) : []
      end

      def dev?(folder, grant)
        grant.administers? && asked_by?(grant) && dev_folders.include?(folder)
      end

      def asks_on?
        machine.dig("asks", "on") == true
      end

      def asker
        approver = details.to_h.dig("approved", "by")
        approver if approver.present? && operators.include?(approver)
      end

      def asked_by?(grant)
        return false if grant.nil? || grant.agent? || grant.subject.blank?

        SCOPES.all? { |scope| grant.permits?(scope) } && asker == grant.subject
      end

      def asks?(program, subject)
        asks_on? && programs.include?(program) && asker.present? && asker == subject
      end

      def ticket!(program, grant, folder: nil)
        raise Resource::Refused, "only the person who linked #{key} asks with its programs" unless asked_by?(grant)
        raise Resource::Refused, "#{key} has no program named #{program.to_s.truncate(40)}" unless programs.include?(program)
        raise Resource::Refused, "asking is off on #{key}. Turn it on there first" unless asks_on?
        grant.administer!("uses dev mode") if folder
        raise Resource::Refused, "dev mode is not on for that folder on #{key}" if folder && !dev?(folder, grant)
        raise Resource::Refused, "#{key} is offline" unless connected?

        self.class.tickets.generate(
          { "machine" => id, "program" => program, "folder" => folder, "subject" => grant.subject },
          purpose: tenant.subdomain, expires_in: TICKET_LASTS
        )
      end
    end
  end
end

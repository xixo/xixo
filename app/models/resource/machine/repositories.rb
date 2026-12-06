class Resource
  class Machine
    module Repositories
      REMOVALS = "removals".freeze
      REMOVED_WITHIN = 2.minutes

      def hosts_git?
        machine["git"] == true
      end

      def owed_removals
        details.to_h[REMOVALS].to_h
      end

      def remove_repository!(repository)
        Resource.where(id: id).update_all([ <<~SQL.squish, repository.id.to_s, repository.key.to_s ])
          details = jsonb_set(details, '{removals}', COALESCE(details -> 'removals', '{}'::jsonb) || jsonb_build_object(?::text, ?::text))
        SQL
        RemoveRepositoriesJob.perform_later(id)
      end

      def settle_removals!
        owed_removals.each do |held, name|
          git(held, { "do" => "delete" }, within: REMOVED_WITHIN).close!
          removal_settled!(held)
          AuditEvent.record(channel: "link", action: "repository_removed", status: "ok", told: "#{key} removed the repository #{name}",
                            arguments: { "key" => key, "repository" => name })
        rescue Resource::Offline
          return
        rescue Resource::Failed => e
          AuditEvent.record(channel: "link", action: "repository_removed", status: "error",
                            told: "#{key} did not remove the repository #{name}, and xixo asks again when it next connects: #{e.message}",
                            arguments: { "key" => key, "repository" => name })
        end
      end

      private

        def removal_settled!(held)
          Resource.where(id: id).update_all([ "details = details #- ARRAY['removals', ?::text]", held ])
        end
    end
  end
end

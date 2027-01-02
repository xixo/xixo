class Problem
  class Watch
    STALLED = 30.minutes
    IGNORED = 2
    IGNORED_FOR = 1.day
    OFFERING = %w[first everyone done].freeze

    def call
      found = { **analysis, **updates, **browsers }
      found.merge!(queue, search) if Tenant.lone?
      found
    end

    private

      def analysis
        waiting = SolidQueue::Job.where(class_name: AnalyzeFeedJob.name, finished_at: nil, scheduled_at: ...STALLED.ago,
                                        concurrency_key: "#{AnalyzeFeedJob.name}/analysis/#{Current.tenant.id}")
                                 .where.missing(:failed_execution)
        return {} unless waiting.exists?
        return {} if Analysis.settled.exists?(finished_at: STALLED.ago..)

        open = Analysis.open.count
        return {} if open.zero?

        stuck = Analysis.where(status: "running").count
        { "check:analysis" => {
          title: "Analysis has stopped moving",
          cause: "No file finished its analysis in the last 30 minutes, while #{files(open)} #{open == 1 ? 'is' : 'are'} " \
                 "in line. #{stuck.zero? ? 'None is being read now.' : "#{files(stuck)} #{stuck == 1 ? 'is' : 'are'} being read now."}",
          advice: "Open Activity to see what is being read. If one long recording is being read, wait for it. " \
                  "Otherwise check that your machines and model servers answer in Resources."
        } }
      end

      def updates
        Resource::Machine.active.order(:id).select { |machine| ignoring?(machine) }.to_h do |machine|
          [ "check:updates:#{machine.id}", {
            title: "#{machine.name} is not taking updates",
            cause: "#{machine.name} runs xixo link #{machine.machine['version']} and is connected, but it has not taken " \
                   "the last #{offered_since(machine)} releases xixo offered it.",
            advice: "On Linux, run sudo systemctl start xixo-link-fetch.service on that machine. On a Mac, run the " \
                    "link-up command again."
          } ]
        end
      end

      def browsers
        from = Current.tenant.origin

        Resource::S3.active.order(:id).select { |store| store.keeps_browsers_out?(from) }.to_h do |store|
          called = store.name.presence || store.key

          [ "check:cors:#{store.id}", {
            title: "A browser cannot send files to #{called}",
            cause: "#{called} takes uploads straight from a browser, but the bucket's CORS rules do not allow PUT from #{from}. " \
                   "Uploads from the phone and downloads still work.",
            advice: "Allow PUT from #{from} in the bucket's CORS rules, with the headers content-type and x-amz-checksum-sha256."
          } ]
        end
      rescue Tenant::Unconfigured
        {}
      end

      def ignoring?(machine)
        machine.connected? && machine.wants_update? && offered_since(machine) >= IGNORED
      end

      def offered_since(machine)
        offers = LinkRollout.where(phase: OFFERING, started_at: (machine.last_updated_at || machine.created_at)..).pluck(:started_at)
        offers.any? { |at| at < IGNORED_FOR.ago } ? offers.size : 0
      end

      def queue
        return {} if Health.checks[:queue]

        { "check:queue" => {
          title: "Background work is falling behind",
          cause: "A background job has waited more than ten minutes to start.",
          advice: "Check that the worker container is running and has enough memory. Restart it if it stays behind."
        } }
      end

      def search
        return {} if SearchIndex.healthy?

        { "check:search" => {
          title: "Search is not answering",
          cause: "xixo could not reach OpenSearch, so searches fail and new files are not indexed.",
          advice: "Check that the OpenSearch container is running and that its disk is not full."
        } }
      end

      def files(count) = "#{count} #{'file'.pluralize(count)}"
  end
end

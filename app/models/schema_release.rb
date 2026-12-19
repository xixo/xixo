class SchemaRelease
  KEY = "xixo_release:".freeze
  MOST = 40

  Held = Data.define(:version, :latest, :at)

  class << self
    def version = Resource::Machine::Downloads.version

    def record!
      held = version
      return if held.blank?

      metadata[KEY + held] = { "latest" => known.max, "at" => Time.current.utc.iso8601 }.to_json
      stale = recorded.sort_by(&:at).reverse.drop(MOST).map { |old| KEY + old.version }
      connection.delete(ActiveRecord::Base.sanitize_sql_array([ "DELETE FROM ar_internal_metadata WHERE key IN (?)", stale ])) if stale.any?
    end

    def recorded
      rows = connection.select_rows(ActiveRecord::Base.sanitize_sql_array([ "SELECT key, value FROM ar_internal_metadata WHERE key LIKE ?", "#{KEY}%" ]))
      rows.filter_map do |key, value|
        held = JSON.parse(value)
        Held.new(version: key.delete_prefix(KEY), latest: held["latest"].to_i, at: held["at"].to_s) if held.is_a?(Hash)
      rescue JSON::ParserError
        nil
      end
    end

    def running_since
      at = recorded.find { |held| held.version == version }&.at
      Time.iso8601(at) if at.present?
    rescue ArgumentError
      nil
    end

    def known = migrations.migrations.map(&:version)
    def applied = migrations.get_all_versions
    def ahead = (applied - known).sort

    def ahead_from
      newest = known.max.to_i
      recorded.select { |held| held.latest > newest }.max_by(&:latest)&.version
    end

    def migration_note
      behind = ahead
      return nil if behind.empty?

      "The database holds #{counted(behind.size)} from #{ahead_from || 'a newer build'} that this build does not have. " \
        "A release adds to the database and removes one release later, so this build runs on it."
    end

    private

      def counted(number) = "#{number} #{'migration'.pluralize(number)}"
      def metadata = pool.internal_metadata
      def migrations = pool.migration_context
      def pool = ActiveRecord::Base.connection_pool
      def connection = ActiveRecord::Base.connection
  end
end

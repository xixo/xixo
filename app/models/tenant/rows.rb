class Tenant
  class Rows
    PASSES = 12

    def initialize(connection, id, named:)
      @connection = connection
      @id = id.to_i
      @named = named
    end

    def delete!
      left = tables

      PASSES.times do
        left = left.reject { |table| deleted?(table) }

        return if left.empty?
      end

      raise Tenant::Refused, "#{@named} still holds rows in #{left.to_sentence}"
    end

    private

      def deleted?(table)
        @connection.transaction(requires_new: true) do
          @connection.delete("DELETE FROM #{@connection.quote_table_name(table)} WHERE tenant_id = #{@id}")
        end

        true
      rescue ActiveRecord::InvalidForeignKey
        false
      end

      def tables
        @connection.select_values(<<~SQL.squish)
          SELECT table_name FROM information_schema.columns
          WHERE table_schema = current_schema() AND column_name = 'tenant_id'
          ORDER BY table_name
        SQL
      end
  end
end

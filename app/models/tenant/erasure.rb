class Tenant
  class Erasure
    attr_reader :tenant

    def initialize(tenant)
      @tenant = tenant
    end

    def run!
      raise Tenant::Refused, "#{tenant.subdomain} is still open" if tenant.closing_at.nil?

      Tenant.switch(tenant) do
        empty_storage
        purge_uploads
      end

      EmbeddedIssuer.forget!(tenant) if EmbeddedIssuer.on?
      SearchIndex.forget!(tenant)
      Tenant.switch(tenant) { delete_rows }
      tenant.delete
    end

    private

      def empty_storage
        Resource::S3.where(locked: true).find_each do |store|
          next if store.details["prefix"].blank?

          store.empty!
        end
      end

      def purge_uploads
        ActiveStorage::Blob.find_each(&:purge)
      end

      def delete_rows
        Rows.new(connection, tenant.id, named: tenant.subdomain).delete!
      end

      def connection
        ActiveRecord::Base.connection
      end
  end
end

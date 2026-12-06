class CatalogRepositoryJob < ApplicationJob
  queue_as :sync

  discard_on ActiveRecord::RecordNotFound

  def perform(resource_id)
    Resource::Repository.active.find_by(id: resource_id)&.catalog_soon
  end
end

class ChooseWhereBigFilesLand < ActiveRecord::Migration[8.1]
  def change
    add_column :resources, :default_large_files, :boolean, default: false, null: false
    add_index :resources, :tenant_id, unique: true, where: "default_large_files",
              name: "index_resources_on_one_default_large_files_per_tenant"
    add_column :link_exchanges, :blob_id, :bigint
  end
end

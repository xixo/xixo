class AddPartsToDirectUploads < ActiveRecord::Migration[8.1]
  def change
    add_column :direct_uploads, :upload_id, :string
    add_column :direct_uploads, :part_size, :bigint
  end
end

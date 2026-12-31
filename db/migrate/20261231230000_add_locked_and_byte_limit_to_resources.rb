class AddLockedAndByteLimitToResources < ActiveRecord::Migration[8.1]
  def change
    add_column :resources, :locked, :boolean, default: false, null: false
    add_column :resources, :byte_limit, :bigint
  end
end

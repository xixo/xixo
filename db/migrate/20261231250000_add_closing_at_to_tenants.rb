class AddClosingAtToTenants < ActiveRecord::Migration[8.1]
  def change
    add_column :tenants, :closing_at, :datetime
  end
end

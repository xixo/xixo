class AddDefaultsOfferedToTenants < ActiveRecord::Migration[8.1]
  def change
    add_column :tenants, :defaults_offered, :jsonb, null: false, default: []
  end
end

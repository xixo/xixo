class CreateMeasures < ActiveRecord::Migration[8.1]
  include TenantIsolation

  def up
    create_table :measures do |t|
      t.references :tenant, null: false, foreign_key: true, index: false
      t.string :name, null: false
      t.string :label, null: false, default: ""
      t.datetime :hour, null: false
      t.float :value, null: false

      t.index [ :tenant_id, :name, :label, :hour ], unique: true
      t.index [ :tenant_id, :hour ]
    end

    enable_row_level_security(:measures)
  end

  def down
    drop_table :measures
  end
end

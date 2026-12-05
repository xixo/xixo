class CreateTallies < ActiveRecord::Migration[8.1]
  include TenantIsolation

  def up
    create_table :tallies do |t|
      t.references :tenant, null: false, foreign_key: true
      t.date :day, null: false
      t.string :name, null: false
      t.bigint :count, null: false, default: 0
      t.timestamps

      t.index [ :tenant_id, :day, :name ], unique: true
    end

    enable_row_level_security(:tallies)
  end

  def down
    drop_table :tallies
  end
end

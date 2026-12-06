class CreateUpdateChecks < ActiveRecord::Migration[8.1]
  include TenantIsolation

  def up
    create_table :update_checks do |t|
      t.references :tenant, null: false, foreign_key: true, index: false
      t.string :version, null: false
      t.jsonb :checks, null: false, default: []
      t.datetime :started_at, null: false
      t.datetime :finished_at
      t.timestamps

      t.index [ :tenant_id, :version ], unique: true
    end

    enable_row_level_security(:update_checks)
  end

  def down
    drop_table :update_checks
  end
end

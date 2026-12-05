class CreateProposalsAndCharters < ActiveRecord::Migration[8.1]
  include TenantIsolation

  def up
    add_reference :feeds, :space, foreign_key: { to_table: :resources }, index: false
    add_index :feeds, [ :tenant_id, :space_id ], unique: true, where: "space_id IS NOT NULL"

    create_table :proposals do |t|
      t.references :tenant, null: false, foreign_key: true
      t.references :space, null: false, foreign_key: { to_table: :resources }
      t.references :feed, null: false, foreign_key: true
      t.references :analysis, foreign_key: true
      t.references :run, foreign_key: true
      t.references :from_resource, foreign_key: { to_table: :resources }
      t.string :from_path
      t.string :into, null: false, default: ""
      t.string :reason, null: false, default: ""
      t.string :status, null: false, default: "proposed"
      t.string :decided_by
      t.datetime :decided_at
      t.timestamps

      t.index [ :tenant_id, :space_id, :status ]
      t.index [ :space_id, :feed_id ], unique: true, where: "status = 'proposed'"
    end

    enable_row_level_security(:proposals)
  end

  def down
    drop_table :proposals
    remove_index :feeds, [ :tenant_id, :space_id ]
    remove_reference :feeds, :space
  end
end

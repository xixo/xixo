class CreateWatches < ActiveRecord::Migration[8.1]
  include TenantIsolation

  def up
    create_table :watches do |t|
      t.references :tenant, null: false, foreign_key: true, index: false
      t.references :feed, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :subject, null: false
      t.float :seconds, null: false, default: 0
      t.float :length
      t.datetime :finished_at
      t.timestamps

      t.index [ :feed_id, :subject ], unique: true
      t.index [ :tenant_id, :subject, :updated_at ]
    end

    enable_row_level_security(:watches)
  end

  def down
    drop_table :watches
  end
end

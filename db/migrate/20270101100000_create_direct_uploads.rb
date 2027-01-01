class CreateDirectUploads < ActiveRecord::Migration[8.1]
  include TenantIsolation

  def up
    create_table :direct_uploads do |t|
      t.references :tenant, null: false, foreign_key: true, index: false
      t.references :resource, null: false, foreign_key: { on_delete: :cascade }
      t.string :token, null: false
      t.string :path, null: false
      t.string :locator_key, null: false
      t.string :mime, null: false
      t.bigint :size, null: false
      t.string :digest
      t.string :subject
      t.datetime :expires_at, null: false
      t.timestamps

      t.index :token, unique: true
      t.index [ :tenant_id, :expires_at ]
    end

    enable_row_level_security(:direct_uploads)
  end

  def down
    drop_table :direct_uploads
  end
end

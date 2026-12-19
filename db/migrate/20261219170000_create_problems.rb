class CreateProblems < ActiveRecord::Migration[8.1]
  include TenantIsolation

  def up
    create_table :problems do |t|
      t.references :tenant, null: false, foreign_key: true, index: false
      t.string :signature, null: false
      t.string :kind, null: false
      t.string :error_class
      t.string :message
      t.string :place
      t.string :source
      t.string :version
      t.jsonb :ids, null: false, default: {}
      t.integer :times, null: false, default: 0
      t.string :title
      t.string :cause
      t.string :advice
      t.string :explained_by
      t.datetime :explained_at
      t.integer :explain_tries, null: false, default: 0
      t.datetime :explain_tried_at
      t.datetime :first_at, null: false
      t.datetime :last_at, null: false
      t.datetime :closed_at
      t.timestamps

      t.index [ :tenant_id, :signature ], unique: true
      t.index [ :tenant_id, :closed_at, :last_at ]
    end

    enable_row_level_security(:problems)
  end

  def down
    drop_table :problems
  end
end

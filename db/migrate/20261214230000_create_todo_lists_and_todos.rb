class CreateTodoListsAndTodos < ActiveRecord::Migration[8.1]
  include TenantIsolation

  def up
    create_table :todo_lists do |t|
      t.references :tenant, null: false, foreign_key: true, index: false
      t.string :title, null: false
      t.string :readers, array: true
      t.boolean :inbox, null: false, default: false
      t.string :made_by, null: false, default: "person"
      t.timestamps

      t.index [ :tenant_id, :title ]
    end

    create_table :todos do |t|
      t.references :tenant, null: false, foreign_key: true, index: false
      t.references :todo_list, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :feed, foreign_key: { on_delete: :nullify }
      t.string :text, null: false
      t.date :due_on
      t.integer :position, null: false, default: 0
      t.datetime :done_at
      t.string :made_by, null: false, default: "person"
      t.string :done_by
      t.timestamps

      t.index [ :todo_list_id, :done_at, :position ]
      t.index [ :tenant_id, :due_on ], where: "done_at IS NULL"
    end

    enable_row_level_security(:todo_lists)
    enable_row_level_security(:todos)
  end

  def down
    drop_table :todos
    drop_table :todo_lists
  end
end

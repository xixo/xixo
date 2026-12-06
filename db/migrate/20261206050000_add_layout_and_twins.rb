class AddLayoutAndTwins < ActiveRecord::Migration[8.1]
  def change
    add_column :schedules, :layout, :string, null: false, default: ""
    add_column :proposals, :kind, :string, null: false, default: "move"
    add_column :proposals, :twin_path, :string
  end
end

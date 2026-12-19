class AddAppToProblems < ActiveRecord::Migration[8.1]
  def change
    add_column :problems, :app, :string
    add_column :problems, :screen, :string
    add_column :problems, :platform, :string
    add_column :problems, :stack, :jsonb, null: false, default: []
  end
end

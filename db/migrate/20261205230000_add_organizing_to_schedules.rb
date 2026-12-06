class AddOrganizingToSchedules < ActiveRecord::Migration[8.1]
  def change
    add_column :schedules, :organizes, :boolean, null: false, default: false
    add_column :schedules, :moves_per_run, :integer
    add_column :schedules, :bytes_per_run, :bigint
    add_column :proposals, :size, :bigint
  end
end

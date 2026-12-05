class AddSpeaksForToSchedules < ActiveRecord::Migration[8.1]
  def change
    add_column :schedules, :speaks_for, :string
  end
end

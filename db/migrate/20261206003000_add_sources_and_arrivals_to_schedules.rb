class AddSourcesAndArrivalsToSchedules < ActiveRecord::Migration[8.1]
  def change
    add_column :schedules, :sources, :jsonb, null: false, default: []
    add_column :schedules, :arrived, :jsonb, null: false, default: []
    add_column :schedules, :arrivals_noticed_at, :datetime
  end
end

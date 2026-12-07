class AddOrganizerChoices < ActiveRecord::Migration[8.1]
  def change
    add_column :schedules, :runs_on_id, :bigint
    add_column :proposals, :sure, :boolean, default: false, null: false
  end
end

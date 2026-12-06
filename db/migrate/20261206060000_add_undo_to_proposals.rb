class AddUndoToProposals < ActiveRecord::Migration[8.1]
  def change
    add_column :proposals, :undo_run_id, :bigint
    add_column :proposals, :undone_at, :datetime
    add_column :proposals, :undo_error, :string
  end
end

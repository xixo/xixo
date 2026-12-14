class ALinkSaysWhenItStartsAQuestion < ActiveRecord::Migration[8.1]
  def change
    add_column :link_exchanges, :started_at, :datetime
  end
end

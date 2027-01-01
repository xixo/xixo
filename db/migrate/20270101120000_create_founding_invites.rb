class CreateFoundingInvites < ActiveRecord::Migration[8.1]
  def change
    create_table :founding_invites do |t|
      t.string :digest, null: false
      t.string :note
      t.datetime :expires_at
      t.datetime :redeemed_at
      t.string :redeemed_by
      t.string :subdomain
      t.timestamps
    end

    add_index :founding_invites, :digest, unique: true
  end
end

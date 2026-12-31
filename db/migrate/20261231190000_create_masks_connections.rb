class CreateMasksConnections < ActiveRecord::Migration[8.1]
  def change
    create_table :masks_connections do |t|
      t.string :client_id
      t.text :client_secret
      t.text :registration_access_token
      t.string :registration_client_uri
      t.datetime :connected_at
      t.timestamps
    end
  end
end

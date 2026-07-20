# frozen_string_literal: true

# Log of Coinbase Onramp session tokens minted for users.
class CreateOnrampSessions < ActiveRecord::Migration[8.1]
  def change
    create_table :onramp_sessions do |t|
      t.references :user, null: false, foreign_key: true
      t.string :partner_user_ref, null: false
      t.string :token, null: false
      t.text :onramp_url
      t.string :client_ip
      t.boolean :sandbox, null: false, default: false
      t.jsonb :params, null: false, default: {}
      t.datetime :expires_at

      t.timestamps null: false
    end

    add_index :onramp_sessions, :partner_user_ref, unique: true
    add_index :onramp_sessions, :created_at
  end
end

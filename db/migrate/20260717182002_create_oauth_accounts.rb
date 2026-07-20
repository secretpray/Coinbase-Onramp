# frozen_string_literal: true

# Mirrors Cube's OauthAccount: linked external identity providers.
class CreateOauthAccounts < ActiveRecord::Migration[8.1]
  def change
    create_table :oauth_accounts do |t|
      t.references :user, null: false, foreign_key: true
      t.string :provider, null: false
      t.string :uid, null: false
      t.string :access_token
      t.string :refresh_token
      t.datetime :expires_at
      t.jsonb :auth_data, null: false, default: {}

      t.timestamps null: false
    end

    add_index :oauth_accounts, %i[provider uid], unique: true
  end
end

# frozen_string_literal: true

# Mirrors Cube's Account: 1:1 billing account with token, wallet and balance.
class CreateAccounts < ActiveRecord::Migration[8.1]
  def change
    enable_extension "pgcrypto" unless extension_enabled?("pgcrypto")

    create_table :accounts do |t|
      t.references :user, null: false, foreign_key: true, index: { unique: true }
      t.uuid :uuid, null: false, default: -> { "gen_random_uuid()" }
      t.string :token, null: false
      t.string :wallet, limit: 64
      t.decimal :balance, precision: 36, scale: 18, null: false, default: 0
      t.jsonb :extra, null: false, default: {}

      t.timestamps null: false
    end

    add_index :accounts, :uuid, unique: true
    add_index :accounts, :token, unique: true
    add_index :accounts, :wallet, unique: true
  end
end

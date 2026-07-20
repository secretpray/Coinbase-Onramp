# frozen_string_literal: true

class HardenOnrampSafety < ActiveRecord::Migration[8.1]
  def change
    add_column :accounts, :wallet_source, :integer, null: false, default: 0

    add_column :onramp_sessions, :wallet_address, :string
    add_column :onramp_sessions, :blockchains, :jsonb, null: false, default: []
    add_column :onramp_sessions, :assets, :jsonb, null: false, default: []

    reversible do |direction|
      direction.up do
        execute <<~SQL.squish
          UPDATE onramp_sessions
          SET wallet_address = accounts.wallet
          FROM accounts
          WHERE accounts.user_id = onramp_sessions.user_id
            AND onramp_sessions.wallet_address IS NULL
        SQL
      end
    end
  end
end

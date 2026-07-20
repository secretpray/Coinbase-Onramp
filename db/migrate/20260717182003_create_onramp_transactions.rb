# frozen_string_literal: true

# Coinbase Onramp transactions, synced from webhooks and the Transactions API.
# Field names follow the webhook payload (camelCase) mapped to snake_case.
class CreateOnrampTransactions < ActiveRecord::Migration[8.1]
  def change
    create_table :onramp_transactions do |t|
      t.references :user, null: false, foreign_key: true
      t.references :account, null: false, foreign_key: true
      t.string :transaction_id, null: false
      t.string :partner_user_ref
      t.integer :status, null: false, default: 0
      t.string :status_raw
      t.string :event_type
      t.string :purchase_currency
      t.string :purchase_network
      t.decimal :purchase_amount, precision: 36, scale: 18
      t.string :payment_currency
      t.decimal :payment_subtotal, precision: 36, scale: 18
      t.decimal :payment_total, precision: 36, scale: 18
      t.decimal :payment_total_usd, precision: 36, scale: 18
      t.decimal :coinbase_fee, precision: 36, scale: 18
      t.decimal :network_fee, precision: 36, scale: 18
      t.decimal :exchange_rate, precision: 36, scale: 18
      t.string :payment_method
      t.string :country
      t.string :tx_hash
      t.string :wallet_address
      t.string :user_type
      t.string :coinbase_user_id
      t.boolean :sandbox, null: false, default: false
      t.boolean :balance_credited, null: false, default: false
      t.datetime :remote_created_at
      t.datetime :remote_completed_at
      t.jsonb :payload, null: false, default: {}

      t.timestamps null: false
    end

    add_index :onramp_transactions, :transaction_id, unique: true
    add_index :onramp_transactions, :partner_user_ref
    add_index :onramp_transactions, :status
    add_index :onramp_transactions, :created_at
  end
end

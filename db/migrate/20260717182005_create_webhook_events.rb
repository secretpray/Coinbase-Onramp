# frozen_string_literal: true

# Raw Coinbase webhook deliveries with signature verification and
# processing state, for idempotency, auditing and reprocessing.
class CreateWebhookEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :webhook_events do |t|
      t.string :event_id, null: false
      t.string :event_type
      t.jsonb :payload, null: false, default: {}
      t.boolean :signature_valid, null: false, default: false
      t.boolean :processed, null: false, default: false
      t.text :processing_error
      t.datetime :received_at, null: false
      t.datetime :processed_at
      t.references :onramp_transaction, foreign_key: true

      t.timestamps null: false
    end

    add_index :webhook_events, :event_id, unique: true
    add_index :webhook_events, :event_type
    add_index :webhook_events, :processed
  end
end

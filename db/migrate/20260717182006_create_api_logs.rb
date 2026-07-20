# frozen_string_literal: true

# Audit log of every outgoing request to the Coinbase CDP API.
class CreateApiLogs < ActiveRecord::Migration[8.1]
  def change
    create_table :api_logs do |t|
      t.references :user, foreign_key: true
      t.string :service, null: false
      t.string :method, null: false
      t.string :url, null: false
      t.jsonb :request_body
      t.integer :response_status
      t.jsonb :response_body
      t.integer :duration_ms

      t.timestamps null: false
    end

    add_index :api_logs, :service
    add_index :api_logs, :created_at
  end
end

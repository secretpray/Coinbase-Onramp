# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_07_20_100000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pgcrypto"

  create_table "accounts", force: :cascade do |t|
    t.decimal "balance", precision: 36, scale: 18, default: "0.0", null: false
    t.datetime "created_at", null: false
    t.jsonb "extra", default: {}, null: false
    t.string "token", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.uuid "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.string "wallet", limit: 64
    t.integer "wallet_source", default: 0, null: false
    t.index ["token"], name: "index_accounts_on_token", unique: true
    t.index ["user_id"], name: "index_accounts_on_user_id", unique: true
    t.index ["uuid"], name: "index_accounts_on_uuid", unique: true
    t.index ["wallet"], name: "index_accounts_on_wallet", unique: true
  end

  create_table "api_logs", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "duration_ms"
    t.string "method", null: false
    t.jsonb "request_body"
    t.jsonb "response_body"
    t.integer "response_status"
    t.string "service", null: false
    t.datetime "updated_at", null: false
    t.string "url", null: false
    t.bigint "user_id"
    t.index ["created_at"], name: "index_api_logs_on_created_at"
    t.index ["service"], name: "index_api_logs_on_service"
    t.index ["user_id"], name: "index_api_logs_on_user_id"
  end

  create_table "oauth_accounts", force: :cascade do |t|
    t.string "access_token"
    t.jsonb "auth_data", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "expires_at"
    t.string "provider", null: false
    t.string "refresh_token"
    t.string "uid", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["provider", "uid"], name: "index_oauth_accounts_on_provider_and_uid", unique: true
    t.index ["user_id"], name: "index_oauth_accounts_on_user_id"
  end

  create_table "onramp_sessions", force: :cascade do |t|
    t.jsonb "assets", default: [], null: false
    t.jsonb "blockchains", default: [], null: false
    t.string "client_ip"
    t.datetime "created_at", null: false
    t.datetime "expires_at"
    t.text "onramp_url"
    t.jsonb "params", default: {}, null: false
    t.string "partner_user_ref", null: false
    t.boolean "sandbox", default: false, null: false
    t.string "token", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.string "wallet_address"
    t.index ["created_at"], name: "index_onramp_sessions_on_created_at"
    t.index ["partner_user_ref"], name: "index_onramp_sessions_on_partner_user_ref", unique: true
    t.index ["user_id"], name: "index_onramp_sessions_on_user_id"
  end

  create_table "onramp_sync_states", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "last_completed_at"
    t.string "scope", null: false
    t.datetime "updated_at", null: false
    t.index ["scope"], name: "index_onramp_sync_states_on_scope", unique: true
  end

  create_table "onramp_transactions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.boolean "balance_credited", default: false, null: false
    t.decimal "coinbase_fee", precision: 36, scale: 18
    t.string "coinbase_user_id"
    t.string "country"
    t.datetime "created_at", null: false
    t.string "event_type"
    t.decimal "exchange_rate", precision: 36, scale: 18
    t.decimal "network_fee", precision: 36, scale: 18
    t.string "partner_user_ref"
    t.jsonb "payload", default: {}, null: false
    t.string "payment_currency"
    t.string "payment_method"
    t.decimal "payment_subtotal", precision: 36, scale: 18
    t.decimal "payment_total", precision: 36, scale: 18
    t.decimal "payment_total_usd", precision: 36, scale: 18
    t.decimal "purchase_amount", precision: 36, scale: 18
    t.string "purchase_currency"
    t.string "purchase_network"
    t.datetime "remote_completed_at"
    t.datetime "remote_created_at"
    t.boolean "sandbox", default: false, null: false
    t.integer "status", default: 0, null: false
    t.string "status_raw"
    t.string "transaction_id", null: false
    t.string "tx_hash"
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.string "user_type"
    t.string "wallet_address"
    t.index ["account_id"], name: "index_onramp_transactions_on_account_id"
    t.index ["created_at"], name: "index_onramp_transactions_on_created_at"
    t.index ["partner_user_ref"], name: "index_onramp_transactions_on_partner_user_ref"
    t.index ["status"], name: "index_onramp_transactions_on_status"
    t.index ["transaction_id"], name: "index_onramp_transactions_on_transaction_id", unique: true
    t.index ["user_id"], name: "index_onramp_transactions_on_user_id"
  end

  create_table "user_profiles", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "locale", default: "en", null: false
    t.jsonb "social", default: {}, null: false
    t.integer "table_items_per_page"
    t.integer "theme", default: 0, null: false
    t.string "timezone"
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["user_id"], name: "index_user_profiles_on_user_id", unique: true
  end

  create_table "users", force: :cascade do |t|
    t.boolean "admin", default: false, null: false
    t.datetime "confirmation_sent_at"
    t.string "confirmation_token"
    t.datetime "confirmed_at"
    t.datetime "created_at", null: false
    t.datetime "current_sign_in_at"
    t.string "current_sign_in_ip"
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.jsonb "extra", default: {"referer" => nil}, null: false
    t.datetime "last_sign_in_at"
    t.string "last_sign_in_ip"
    t.datetime "remember_created_at"
    t.datetime "reset_password_sent_at"
    t.string "reset_password_token"
    t.integer "sign_in_count", default: 0, null: false
    t.serial "uid", null: false
    t.string "unconfirmed_email"
    t.datetime "updated_at", null: false
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["uid"], name: "index_users_on_uid", unique: true
  end

  create_table "webhook_events", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "event_id", null: false
    t.string "event_type"
    t.bigint "onramp_transaction_id"
    t.jsonb "payload", default: {}, null: false
    t.boolean "processed", default: false, null: false
    t.datetime "processed_at"
    t.text "processing_error"
    t.datetime "received_at", null: false
    t.boolean "signature_valid", default: false, null: false
    t.datetime "updated_at", null: false
    t.index ["event_id"], name: "index_webhook_events_on_event_id", unique: true
    t.index ["event_type"], name: "index_webhook_events_on_event_type"
    t.index ["onramp_transaction_id"], name: "index_webhook_events_on_onramp_transaction_id"
    t.index ["processed"], name: "index_webhook_events_on_processed"
  end

  add_foreign_key "accounts", "users"
  add_foreign_key "api_logs", "users"
  add_foreign_key "oauth_accounts", "users"
  add_foreign_key "onramp_sessions", "users"
  add_foreign_key "onramp_transactions", "accounts"
  add_foreign_key "onramp_transactions", "users"
  add_foreign_key "user_profiles", "users"
  add_foreign_key "webhook_events", "onramp_transactions"
end

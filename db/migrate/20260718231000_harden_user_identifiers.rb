# frozen_string_literal: true

class HardenUserIdentifiers < ActiveRecord::Migration[8.1]
  def up
    execute "CREATE SEQUENCE IF NOT EXISTS users_uid_seq"
    execute "SELECT setval('users_uid_seq', COALESCE((SELECT MAX(uid) FROM users), 0) + 1, false)"
    execute "ALTER TABLE users ALTER COLUMN uid SET DEFAULT nextval('users_uid_seq')"
  end

  def down
    execute "ALTER TABLE users ALTER COLUMN uid DROP DEFAULT"
    execute "DROP SEQUENCE IF EXISTS users_uid_seq"
  end
end

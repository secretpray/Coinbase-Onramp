# frozen_string_literal: true

class CreateOnrampSyncStates < ActiveRecord::Migration[8.1]
  def change
    create_table :onramp_sync_states do |t|
      t.string :scope, null: false
      t.datetime :last_completed_at
      t.timestamps
    end

    add_index :onramp_sync_states, :scope, unique: true
  end
end

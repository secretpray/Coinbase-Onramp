# frozen_string_literal: true

# Mirrors Cube's UserProfile: locale, theme and UI preferences.
class CreateUserProfiles < ActiveRecord::Migration[8.1]
  def change
    create_table :user_profiles do |t|
      t.references :user, null: false, foreign_key: true, index: { unique: true }
      t.string :locale, null: false, default: "en"
      t.integer :theme, null: false, default: 0
      t.string :timezone
      t.integer :table_items_per_page
      t.jsonb :social, null: false, default: {}

      t.timestamps null: false
    end
  end
end

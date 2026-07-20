# frozen_string_literal: true

class AddSystemThemePreference < ActiveRecord::Migration[8.1]
  def up
    # 0 was light and 1 was dark. Re-map the persisted values so 0 becomes the
    # new system default, while existing dark-mode users retain dark mode.
    execute "UPDATE user_profiles SET theme = 2 WHERE theme = 1"
    change_column_default :user_profiles, :theme, from: 0, to: 0
  end

  def down
    execute "UPDATE user_profiles SET theme = 1 WHERE theme = 2"
    change_column_default :user_profiles, :theme, from: 0, to: 0
  end
end

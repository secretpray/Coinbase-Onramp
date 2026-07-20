# frozen_string_literal: true

# Cube-compatible user profile: locale, theme and UI preferences.
class UserProfile < ApplicationRecord
  belongs_to :user

  enum :theme, { system: 0, light: 1, dark: 2 }, default: :system, scopes: false

  LOCALES = %w[en de it uk].freeze

  validates :locale, inclusion: { in: LOCALES }
end

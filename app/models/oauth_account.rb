# frozen_string_literal: true

# Cube-compatible linked external account (OAuth identity provider).
class OauthAccount < ApplicationRecord
  belongs_to :user

  encrypts :access_token
  encrypts :refresh_token

  validates :provider, presence: true
  validates :uid, presence: true, uniqueness: { scope: :provider }

  SUPPORTED = %w[google_oauth2 github].freeze

  # Providers are enabled only when credentials are present in the ENV,
  # so the app boots cleanly without them.
  def self.available_providers
    SUPPORTED.select { |p| ENV["ONRAMP_#{p.upcase}_CLIENT_ID"].present? }
  end
end

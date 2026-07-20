# frozen_string_literal: true

module Coinbase
  # Builds the Coinbase-hosted Onramp URL from a session token plus optional
  # customization parameters, per "Generating an Onramp URL":
  #
  #   https://pay.coinbase.com/buy/select-asset?sessionToken=...
  #   (sandbox: https://pay-sandbox.coinbase.com/buy/select-asset?sessionToken=...)
  #
  # Supported params: sessionToken, partnerUserRef (< 50 chars, required for
  # the Transaction Status API), redirectUrl (domain must be allowlisted in
  # CDP Portal for production), defaultAsset, defaultNetwork,
  # presetFiatAmount, presetCryptoAmount, fiatCurrency, defaultPaymentMethod,
  # defaultExperience (buy|send).
  class BuildOnrampUrl < ApplicationService
    PATH = "/buy/select-asset"

    ALLOWED_PARAMS = %i[
      partnerUserRef redirectUrl defaultAsset defaultNetwork
      presetFiatAmount presetCryptoAmount fiatCurrency
      defaultPaymentMethod defaultExperience
    ].freeze

    def initialize(session_token:, **params)
      @session_token = session_token
      @params = params.slice(*ALLOWED_PARAMS).compact_blank
      @settings = Rails.configuration.x.onramp
    end

    def call
      query = URI.encode_www_form({ sessionToken: @session_token }.merge(@params))
      ok("https://#{@settings.widget_host}#{PATH}?#{query}")
    end
  end
end

# frozen_string_literal: true

module Coinbase
  # POST /onramp/v1/buy/quote - fee/rate estimate for a purchase
  # ("Generating Quotes"). Quotes are estimates; rate limited to 10 rps per
  # app ID, so the UI fetches them on demand (button), not on every keystroke.
  class GetBuyQuote < ApplicationService
    PATH = "/onramp/v1/buy/quote"

    def initialize(user:, payment_amount:, purchase_currency:, payment_currency: nil,
                   payment_method: nil, purchase_network: nil, country: nil, subdivision: nil)
      @user = user
      @settings = Rails.configuration.x.onramp
      @payment_amount = payment_amount
      @purchase_currency = purchase_currency
      @payment_currency = payment_currency.presence || @settings.default_fiat_currency
      @payment_method = payment_method.presence || "CARD"
      @purchase_network = purchase_network
      @country = country.presence || @settings.default_country
      @subdivision = subdivision
    end

    def call
      return error(I18n.t("service_errors.api_not_configured")) unless @settings.api_configured?

      result = Client.new(user: @user).post(PATH, service: "buy_quote", body: request_body)
      return result unless result[:status] == :ok

      ok(result[:data]["data"] || result[:data])
    end

    private

    def request_body
      body = {
        purchase_currency: @purchase_currency,
        payment_amount: format("%.2f", @payment_amount.to_d),
        payment_currency: @payment_currency,
        payment_method: @payment_method,
        country: @country
      }
      body[:purchase_network] = @purchase_network if @purchase_network.present?
      body[:subdivision] = @subdivision if @subdivision.present?
      body
    end
  end
end

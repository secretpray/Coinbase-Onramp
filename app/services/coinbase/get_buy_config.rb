# frozen_string_literal: true

module Coinbase
  # GET /onramp/v1/buy/config - countries, subdivisions and payment methods
  # currently supported by Coinbase. It is deliberately cached: it is used
  # only when deployment policy has not configured all default choices.
  class GetBuyConfig < ApplicationService
    PATH = "/onramp/v1/buy/config"
    CACHE_TTL = 1.hour

    def initialize(user: nil)
      @user = user
    end

    def call
      cache_key = "coinbase/buy_config"
      cached = Rails.cache.read(cache_key)
      return ok(cached) if cached.present?

      result = Client.new(user: @user).get(PATH, service: "buy_config")
      return result unless result[:status] == :ok

      data = result[:data]["data"] || result[:data]
      Rails.cache.write(cache_key, data, expires_in: CACHE_TTL)
      ok(data)
    end
  end
end

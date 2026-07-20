# frozen_string_literal: true

module Coinbase
  # GET /onramp/v1/buy/options?country=..&subdivision=.. - payment and
  # purchase currencies (assets/networks) available for a location.
  class GetBuyOptions < ApplicationService
    PATH = "/onramp/v1/buy/options"
    CACHE_TTL = 1.hour

    def initialize(country:, subdivision: nil, user: nil)
      @country = country
      @subdivision = subdivision
      @user = user
    end

    def call
      cache_key = "coinbase/buy_options/#{@country}/#{@subdivision.presence || 'none'}"
      cached = Rails.cache.read(cache_key)
      return ok(cached) if cached.present?

      params = { country: @country }
      params[:subdivision] = @subdivision if @subdivision.present?

      result = Client.new(user: @user).get(PATH, service: "buy_options", params: params)
      return result unless result[:status] == :ok

      data = result[:data]["data"] || result[:data]
      Rails.cache.write(cache_key, data, expires_in: CACHE_TTL)
      ok(data)
    end
  end
end

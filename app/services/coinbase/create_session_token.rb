# frozen_string_literal: true

module Coinbase
  # Creates a Coinbase Onramp session token for a user's wallet.
  #
  #   POST /onramp/v1/token
  #   { addresses: [{ address:, blockchains: [...] }], assets: [...], clientIp: }
  #
  # The token is single-use and expires after 5 minutes. +client_ip+ must be
  # the real end-user IP (never raw X-Forwarded-For - it is spoofable; Rails
  # +request.remote_ip+ already handles trusted proxies).
  class CreateSessionToken < ApplicationService
    PATH = "/onramp/v1/token"

    def initialize(user:, client_ip:, blockchains: nil, assets: nil)
      @user = user
      @client_ip = client_ip
      @settings = Rails.configuration.x.onramp
      @blockchains = blockchains.presence || @settings.default_blockchains
      @assets = assets.presence || @settings.default_assets
    end

    def call
      account = @user.account
      wallet = account&.wallet
      return error(I18n.t("service_errors.no_destination_wallet")) if wallet.blank?
      if !@settings.sandbox? && !account.usable_for_real_onramp?
        return error(I18n.t("service_errors.generated_wallet_blocked"))
      end
      return error(I18n.t("service_errors.api_not_configured")) unless @settings.api_configured?

      result = Client.new(user: @user).post(PATH, service: "session_token", body: request_body)
      return result unless result[:status] == :ok

      token = result[:data]["token"]
      return error(I18n.t("service_errors.no_session_token"), result[:data]) if token.blank?

      ok({ "token" => token, "channel_id" => result[:data]["channel_id"] })
    end

    private

    def request_body
      {
        addresses: [ { address: @user.account.wallet, blockchains: @blockchains } ],
        assets: @assets,
        clientIp: @client_ip
      }
    end
  end
end

# frozen_string_literal: true

module Coinbase
  # Requests a small amount of real testnet funds from the CDP Faucet API.
  # This is intentionally a development-only convenience: sandbox Onramp
  # simulates a payment and never creates an on-chain balance by itself.
  class RequestTestnetFunds < ApplicationService
    PATH = "/platform/v2/evm/faucet"
    NETWORKS = %w[base-sepolia ethereum-sepolia].freeze
    TOKENS = %w[eth usdc eurc cbbtc].freeze

    def initialize(user:, network:, token:)
      @user = user
      @network = network.to_s
      @token = token.to_s.downcase
      @settings = Rails.configuration.x.onramp
    end

    def call
      return error(I18n.t("service_errors.faucet_development_only")) unless @settings.faucet_development?
      return error(I18n.t("service_errors.api_not_configured")) unless @settings.api_configured?
      return error(I18n.t("service_errors.generated_wallet_blocked")) unless @user.account&.usable_for_real_onramp?
      return error(I18n.t("service_errors.invalid_faucet_request")) unless valid_request?

      result = client.post(PATH, service: "faucet", body: request_body)
      return result unless result[:status] == :ok

      transaction_hash = result[:data]["transactionHash"]
      return error(I18n.t("service_errors.no_faucet_transaction"), result[:data]) if transaction_hash.blank?

      ok(result[:data])
    end

    private

    def client
      Client.new(user: @user, api_host: Onramp::Settings::CDP_API_HOST,
                 base_url: Onramp::Settings::CDP_API_BASE_URL, retry_max: 0)
    end

    def valid_request?
      @network.in?(NETWORKS) && @token.in?(TOKENS)
    end

    def request_body
      { network: @network, address: @user.account.wallet, token: @token }
    end
  end
end

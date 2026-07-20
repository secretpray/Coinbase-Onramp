# frozen_string_literal: true

# Coinbase Onramp integration settings. All values come from ONRAMP_* ENV
# variables (see .env.example), mirroring Cube's CUBE_* convention.
module Onramp
  class Settings
    API_HOST = "api.developer.coinbase.com"
    API_BASE_URL = "https://#{API_HOST}".freeze
    CDP_API_HOST = "api.cdp.coinbase.com"
    CDP_API_BASE_URL = "https://#{CDP_API_HOST}".freeze
    WIDGET_HOST = "pay.coinbase.com"
    WIDGET_SANDBOX_HOST = "pay-sandbox.coinbase.com"

    attr_reader :cdp_api_key_id, :cdp_api_key_secret, :webhook_secret,
                :default_blockchains, :default_assets, :default_fiat_currency,
                :default_country, :default_subdivision, :app_host, :dev_client_ip

    def initialize(env = ENV)
      @cdp_api_key_id = env["ONRAMP_CDP_API_KEY_ID"].presence
      @cdp_api_key_secret = env["ONRAMP_CDP_API_KEY_SECRET"].presence
      @webhook_secret = env["ONRAMP_WEBHOOK_SECRET"].presence
      @sandbox = ActiveModel::Type::Boolean.new.cast(env.fetch("ONRAMP_SANDBOX", "true"))
      @testnet_faucet = ActiveModel::Type::Boolean.new.cast(
        env.fetch("ONRAMP_TESTNET_FAUCET", Rails.env.development?.to_s)
      )
      # The product policy belongs to the deployment configuration.  Keeping
      # these empty when unset lets the UI discover Coinbase availability as a
      # fallback instead of silently enabling assets/networks in application
      # code.  Cube deployments explicitly set base + USDC in .env.
      @default_blockchains = csv(env["ONRAMP_DEFAULT_BLOCKCHAINS"])
      @default_assets = csv(env["ONRAMP_DEFAULT_ASSETS"])
      @default_fiat_currency = env.fetch("ONRAMP_DEFAULT_FIAT_CURRENCY", "USD")
      @default_country = env.fetch("ONRAMP_DEFAULT_COUNTRY", "US")
      @default_subdivision = env["ONRAMP_DEFAULT_SUBDIVISION"].presence
      @app_host = env["ONRAMP_APP_HOST"].presence
      @dev_client_ip = env["ONRAMP_DEV_CLIENT_IP"].presence
    end

    def sandbox?
      @sandbox
    end

    # The faucet sends real, publicly visible testnet tokens. It is deliberately
    # unavailable outside local development, even if the environment variable
    # is mistakenly enabled in a deployed environment.
    def faucet_development?
      Rails.env.development? && @testnet_faucet
    end

    def faucet_enabled?
      faucet_development? && api_configured?
    end

    # CDP API credentials are present and JWT signing is possible.
    def api_configured?
      cdp_api_key_id.present? && cdp_api_key_secret.present?
    end

    def webhooks_configured?
      webhook_secret.present?
    end

    def widget_host
      sandbox? ? WIDGET_SANDBOX_HOST : WIDGET_HOST
    end

    private

    def csv(value)
      value.to_s.split(",").map(&:strip).reject(&:blank?)
    end
  end
end

Rails.application.config.to_prepare do
  Rails.configuration.x.onramp = Onramp::Settings.new
end

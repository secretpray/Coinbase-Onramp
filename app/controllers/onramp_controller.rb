# frozen_string_literal: true

require "ostruct"
require "ipaddr"

# The top-up flow: build a session token, mint the Coinbase-hosted Onramp
# URL and hand it to the user (popup + fallback link).
class OnrampController < ApplicationController
  ASSET_NETWORKS = {
    "USDC" => %w[base ethereum],
    "ETH" => %w[base ethereum]
  }.freeze
  ASSETS = ASSET_NETWORKS.keys.freeze
  NETWORKS = ASSET_NETWORKS.values.flatten.uniq.freeze
  FIAT_CURRENCIES = %w[USD EUR GBP CAD].freeze
  PAYMENT_METHODS = %w[CARD APPLE_PAY GOOGLE_PAY ACH_BANK_ACCOUNT FIAT_WALLET].freeze
  FAUCET_NETWORKS = Coinbase::RequestTestnetFunds::NETWORKS.freeze
  FAUCET_TOKENS = Coinbase::RequestTestnetFunds::TOKENS.freeze

  before_action :load_settings
  rate_limit to: 5, within: 1.minute, by: -> { onramp_rate_limit_key }, only: :create
  rate_limit to: 10, within: 1.minute, by: -> { onramp_rate_limit_key }, only: :quote
  rate_limit to: 2, within: 1.hour, by: -> { onramp_rate_limit_key }, only: :faucet

  def new
    @available_options = available_options
    @form = OpenStruct.new(defaults)
    @dev_client_ip_warning = dev_client_ip_missing?
  end

  # POST /onramp - creates the session and renders the "continue to Coinbase"
  # page which auto-opens the hosted widget in a popup.
  def create
    selection = selected_purchase
    unless selection
      redirect_to new_onramp_path, alert: t("errors.choose_supported_pair") and return
    end
    unless valid_payment_amount?
      redirect_to new_onramp_path, alert: t("errors.amount_minimum") and return
    end
    if dev_client_ip_missing?
      redirect_to new_onramp_path, alert: t("errors.dev_client_ip_required") and return
    end

    result = Coinbase::CreateSessionToken.call(
      user: current_user,
      client_ip: effective_client_ip,
      assets: [ selection[:asset] ],
      blockchains: [ selection[:network] ]
    )
    unless result[:status] == :ok
      redirect_to new_onramp_path, alert: result[:message] and return
    end

    @session = build_session_record(result[:data]["token"], selection)
    @onramp_url = @session.onramp_url
  end

  # POST /onramp/quote - on-demand quote preview (buy quote API, 10 rps
  # limit - fetched by explicit button, rendered into a Turbo Frame).
  def quote
    selection = selected_purchase
    result =
      if !valid_payment_amount?
        { status: :error, message: t("errors.amount_minimum") }
      elsif selection
        Coinbase::GetBuyQuote.call(user: current_user, **quote_params(selection))
      else
        { status: :error, message: t("errors.choose_supported_pair") }
      end

    respond_to do |format|
      format.turbo_stream do
        if result[:status] == :ok
          render turbo_stream: turbo_stream.update("quote-result",
                                                   partial: "onramp/quote", locals: { quote: result[:data] })
        else
          render turbo_stream: turbo_stream.update("quote-result",
                                                   partial: "onramp/quote_error", locals: { message: result[:message] })
        end
      end
      format.html { redirect_to new_onramp_path }
    end
  end

  # Development-only testnet funding. The Onramp sandbox does not send assets
  # on-chain, so this is an explicit, rate-limited companion action rather
  # than a misleading side effect of a simulated purchase.
  def faucet
    result = Coinbase::RequestTestnetFunds.call(
      user: current_user, network: params[:faucet_network], token: params[:faucet_token]
    )

    if result[:status] == :ok
      flash[:notice] = t("onramp.faucet_requested", token: params[:faucet_token].to_s.upcase)
      flash[:faucet_transaction_hash] = result[:data]["transactionHash"]
      flash[:faucet_network] = params[:faucet_network]
    else
      flash[:alert] = result[:message]
    end
    redirect_to new_onramp_path
  end

  # GET /onramp/return - redirectUrl target after the hosted widget.
  def return
    @session = current_user.onramp_sessions.find_by(partner_user_ref: params[:partner_user_ref])
    redirect_to new_onramp_path, alert: t("errors.session_not_found") and return unless @session

    @transaction = transaction_for_session
  end

  # Turbo frame target, refreshed while the transaction is pending.
  def return_status
    @session = current_user.onramp_sessions.find_by(partner_user_ref: params[:partner_user_ref])
    return head :not_found unless @session

    @transaction = transaction_for_session
    render partial: "onramp/return_status", locals: { transaction: @transaction }
  end

  private

  def load_settings
    @settings = Rails.configuration.x.onramp
  end

  # Coinbase's Session Token API rejects non-public clientIp values ("private
  # IP addresses are not allowed"). On localhost request.remote_ip is always
  # loopback/private, so development lets ONRAMP_DEV_CLIENT_IP stand in for
  # it. Production always uses the real request IP - never overridable.
  def effective_client_ip
    return request.remote_ip unless Rails.env.development?

    @settings.dev_client_ip.presence || request.remote_ip
  end

  def dev_client_ip_missing?
    Rails.env.development? && @settings.dev_client_ip.blank? && private_client_ip?(request.remote_ip)
  end

  def private_client_ip?(ip)
    addr = IPAddr.new(ip)
    addr.loopback? || addr.private?
  rescue IPAddr::Error
    false
  end

  def defaults
    options = @available_options || fallback_options
    {
      amount: 100, fiat_currency: @settings.default_fiat_currency.presence_in(FIAT_CURRENCIES) || "USD",
      subdivision: @settings.default_subdivision,
      asset: @settings.default_assets.find { |asset| options[:assets].include?(asset) } || options[:assets].first,
      network: @settings.default_blockchains.find { |network| options[:networks].include?(network) } || options[:networks].first,
      payment_method: options[:payment_methods].first || "CARD"
    }
  end

  def quote_params(selection)
    {
      payment_amount: normalized_amount,
      purchase_currency: selection[:asset],
      purchase_network: selection[:network],
      payment_currency: params[:fiat_currency].presence_in(FIAT_CURRENCIES) || @settings.default_fiat_currency,
      payment_method: params[:payment_method].presence_in(PAYMENT_METHODS) || "CARD",
      subdivision: params[:subdivision].presence
    }
  end

  def selected_purchase
    asset = params[:asset].presence_in(ASSETS)
    network = params[:network].presence_in(NETWORKS)
    return unless asset && network && ASSET_NETWORKS.fetch(asset).include?(network)

    { asset: asset, network: network }
  end

  def normalized_amount
    BigDecimal(params[:amount].presence || "100").to_s("F")
  rescue ArgumentError
    nil
  end

  def valid_payment_amount?
    amount = normalized_amount&.to_d
    amount&.>= 5
  end

  def available_options
    configured_assets = configured(@settings.default_assets, ASSETS)
    configured_networks = configured(@settings.default_blockchains, NETWORKS)
    return fallback_options(assets: configured_assets, networks: configured_networks) if configured_assets.present? && configured_networks.present?
    return fallback_options(assets: configured_assets, networks: configured_networks) unless @settings.api_configured?

    config = Coinbase::GetBuyConfig.call(user: current_user)
    return fallback_options(assets: configured_assets, networks: configured_networks) unless config[:status] == :ok

    country = available_country(config[:data])
    return fallback_options(assets: configured_assets, networks: configured_networks) unless country

    result = Coinbase::GetBuyOptions.call(
      user: current_user,
      country: country,
      subdivision: @settings.default_subdivision
    )
    return fallback_options(assets: configured_assets, networks: configured_networks) unless result[:status] == :ok

    data = result[:data].with_indifferent_access
    purchase_currencies = Array(data[:purchase_currencies] || data[:purchaseCurrencies])
    assets = purchase_currencies.filter_map do |currency|
      currency = currency.with_indifferent_access
      [ currency[:id], currency[:symbol] ].find { |value| ASSETS.include?(value) }
    end.uniq
    networks = purchase_currencies.flat_map do |currency|
      Array(currency.with_indifferent_access[:networks]).map { |network| network.with_indifferent_access[:name] }
    end.select { |network| NETWORKS.include?(network) }.uniq
    fiats = Array(data[:payment_currencies] || data[:paymentCurrencies]).filter_map do |currency|
      currency.with_indifferent_access[:id].presence_in(FIAT_CURRENCIES)
    end

    fallback_options(
      assets: configured_assets.presence || assets.presence || ASSETS,
      networks: configured_networks.presence || networks.presence || NETWORKS,
      fiat_currencies: fiats.presence || FIAT_CURRENCIES,
      payment_methods: supported_payment_methods(config[:data], country)
    )
  end

  def fallback_options(assets: nil, networks: nil, fiat_currencies: FIAT_CURRENCIES, payment_methods: PAYMENT_METHODS)
    {
      assets: assets.presence || ASSETS,
      networks: networks.presence || NETWORKS,
      fiat_currencies: fiat_currencies,
      payment_methods: payment_methods.presence || PAYMENT_METHODS
    }
  end

  def configured(values, supported_values)
    values.map { |value| value.to_s.upcase }.filter_map do |value|
      supported_values.find { |supported| supported.casecmp?(value) }
    end.uniq
  end

  def available_country(config)
    countries = Array(config["countries"] || config[:countries])
    preferred = @settings.default_country
    return preferred if preferred.present? && countries.any? { |country| country["id"].to_s.casecmp?(preferred) }

    countries.first&.fetch("id", nil)
  end

  def supported_payment_methods(config, country)
    countries = Array(config["countries"] || config[:countries])
    methods = countries.find { |entry| entry["id"].to_s.casecmp?(country) }
                       &.fetch("payment_methods", [])
                       &.filter_map { |method| method["id"].presence_in(PAYMENT_METHODS) }
    methods.presence || PAYMENT_METHODS
  end

  def onramp_rate_limit_key
    "#{current_user&.id || 'anonymous'}:#{request.remote_ip}"
  end

  def build_session_record(token, selection)
    partner_user_ref = "u#{current_user.id}-#{SecureRandom.alphanumeric(8)}"
    url_params = {
      partnerUserRef: partner_user_ref,
      redirectUrl: onramp_return_url(partner_user_ref: partner_user_ref, host: @settings.app_host || request.host_with_port),
      defaultAsset: selection[:asset],
      defaultNetwork: selection[:network],
      presetFiatAmount: normalized_amount,
      fiatCurrency: params[:fiat_currency].presence_in(FIAT_CURRENCIES),
      defaultPaymentMethod: params[:payment_method].presence_in(PAYMENT_METHODS)
    }.compact

    url = Coinbase::BuildOnrampUrl.call(session_token: token, **url_params)[:data]

    current_user.onramp_sessions.create!(
      partner_user_ref: partner_user_ref,
      token: token,
      onramp_url: url,
      client_ip: request.remote_ip,
      wallet_address: current_user.account.wallet,
      blockchains: [ selection[:network] ],
      assets: [ selection[:asset] ],
      sandbox: @settings.sandbox?,
      params: url_params.transform_keys(&:to_s),
      expires_at: 5.minutes.from_now
    )
  end

  def transaction_for_session
    current_user.onramp_transactions.for_ref(@session.partner_user_ref).recent.first
  end
end

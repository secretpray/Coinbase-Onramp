# frozen_string_literal: true

module OnrampHelper
  PAYMENT_METHOD_KEYS = {
    "CARD" => "card",
    "APPLE_PAY" => "apple_pay",
    "GOOGLE_PAY" => "google_pay",
    "ACH_BANK_ACCOUNT" => "ach",
    "FIAT_WALLET" => "fiat_wallet"
  }.freeze

  ASSET_KEYS = {
    "USDC" => "usdc",
    "ETH" => "eth"
  }.freeze

  NETWORK_KEYS = {
    "base" => "base",
    "ethereum" => "ethereum"
  }.freeze

  FIAT_KEYS = {
    "USD" => "usd",
    "EUR" => "eur",
    "GBP" => "gbp",
    "CAD" => "cad"
  }.freeze

  def onramp_payment_options(methods)
    methods.map { |method| [ onramp_payment_method_label(method), method ] }
  end

  def onramp_asset_options(assets)
    assets.map { |asset| [ onramp_asset_label(asset), asset ] }
  end

  def onramp_network_options(networks)
    networks.map { |network| [ t("onramp_options.network.#{NETWORK_KEYS.fetch(network, network.downcase)}", default: network.humanize), network ] }
  end

  def onramp_fiat_options(currencies)
    currencies.map { |currency| [ t("onramp_options.fiat.#{FIAT_KEYS.fetch(currency, currency.downcase)}", default: currency), currency ] }
  end

  def onramp_payment_method_label(method)
    t("onramp_options.payment.#{PAYMENT_METHOD_KEYS.fetch(method, method.to_s.downcase)}", default: method.to_s.humanize)
  end

  def onramp_asset_label(asset)
    t("onramp_options.asset.#{ASSET_KEYS.fetch(asset, asset.to_s.downcase)}", default: asset)
  end
end

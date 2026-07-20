# frozen_string_literal: true

module Coinbase
  # Ensures an incoming webhook/API transaction still matches the immutable
  # wallet, asset and network snapshot of the Onramp session that created it.
  class ValidateSessionPurchase < ApplicationService
    def initialize(transaction_attrs:, session:)
      @transaction_attrs = transaction_attrs
      @session = session
    end

    def call
      return error(I18n.t("service_errors.wallet_mismatch")) unless wallet_matches?
      return error(I18n.t("service_errors.purchase_mismatch")) unless purchase_matches?

      ok
    end

    private

    def wallet_matches?
      incoming = @transaction_attrs[:wallet_address]
      expected = @session[:wallet_address]
      incoming.present? && expected.present? && incoming.casecmp?(expected)
    end

    def purchase_matches?
      @session[:assets].include?(@transaction_attrs[:purchase_currency]) &&
        @session[:blockchains].include?(@transaction_attrs[:purchase_network])
    end
  end
end

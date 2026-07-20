# frozen_string_literal: true

module Coinbase
  # Resolves the local user/account/sandbox flag for a Coinbase transaction
  # through the OnrampSession that minted its partner_user_ref.
  class AttributeTransaction < ApplicationService
    def initialize(partner_user_ref:)
      @partner_user_ref = partner_user_ref
    end

    def call
      return error(I18n.t("service_errors.blank_partner_ref")) if @partner_user_ref.blank?

      session = OnrampSession.includes(user: :account).find_by(partner_user_ref: @partner_user_ref)
      return error(I18n.t("service_errors.unknown_partner_ref", ref: @partner_user_ref)) unless session

      ok({
        user: session.user,
        account: session.user.account,
        sandbox: session.sandbox,
        wallet_address: session.wallet_address,
        blockchains: session.blockchains,
        assets: session.assets
      })
    end
  end
end

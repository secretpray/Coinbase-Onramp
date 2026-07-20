# frozen_string_literal: true

module Coinbase
  # Pulls a user's transactions from the Transactions Status API
  # (GET /onramp/v1/buy/user/{partner_user_ref}/transactions) and upserts
  # them locally. Fallback for missed webhooks: Coinbase sends no terminal
  # event when a user abandons the widget.
  class SyncUserTransactions < ApplicationService
    PATH_TEMPLATE = "/onramp/v1/buy/user/%<ref>s/transactions"

    def initialize(user:)
      @user = user
    end

    def call
      return error(I18n.t("service_errors.api_not_configured")) unless Rails.configuration.x.onramp.api_configured?

      synced = 0
      errors = []
      refs.each do |ref|
        result = sync_ref(ref)
        result[:status] == :ok ? synced += result[:data][:synced] : errors << "#{ref}: #{result[:message]}"
      end

      errors.any? ? error(errors.join("; "), { synced: synced }) : ok({ synced: synced })
    end

    private

    def refs
      @user.onramp_sessions.order(:created_at).pluck(:partner_user_ref)
    end

    def fetch(ref, page_key: nil)
      params = { page_size: 100 }
      params[:page_key] = page_key if page_key.present?
      Client.new(user: @user).get(format(PATH_TEMPLATE, ref: ref), service: "user_transactions",
                                   params: params)
    end

    def sync_ref(ref)
      synced = 0
      page_key = nil
      loop do
        result = fetch(ref, page_key: page_key)
        return result unless result[:status] == :ok

        synced += upsert_all(result[:data])
        page_key = result[:data]["next_page_key"].presence || result[:data]["nextPageKey"].presence
        break unless page_key
      end
      ok({ synced: synced })
    end

    def upsert_all(data)
      Array(data["transactions"]).count do |raw|
        attrs = TransactionAttributes.from_api(raw)
        attribution = AttributeTransaction.call(partner_user_ref: attrs[:partner_user_ref])
        next false unless attribution[:status] == :ok
        validation = ValidateSessionPurchase.call(transaction_attrs: attrs, session: attribution[:data])
        next false unless validation[:status] == :ok

        tx = OnrampTransaction.upsert_from_payload(attrs.merge(attribution[:data].slice(:user, :account, :sandbox)))
        tx.credit_balance! if tx.success?
        true
      end
    end
  end
end

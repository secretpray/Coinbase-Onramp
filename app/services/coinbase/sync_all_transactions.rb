# frozen_string_literal: true

module Coinbase
  # Admin-wide reconciliation via the Transactions History API
  # (GET /onramp/v1/buy/transactions?start_date=..&end_date=..). The history
  # API returns terminal (SUCCESS/FAILED) transactions only.
  class SyncAllTransactions < ApplicationService
    PATH = "/onramp/v1/buy/transactions"

    def initialize(start_date: 7.days.ago.to_date, end_date: Date.tomorrow, user: nil)
      @start_date = start_date
      @end_date = end_date
      @user = user # for ApiLog attribution only
    end

    def call
      return error(I18n.t("service_errors.api_not_configured")) unless Rails.configuration.x.onramp.api_configured?

      synced = 0
      skipped = 0
      page_key = nil

      loop do
        result = fetch_page(page_key)
        return result unless result[:status] == :ok

        Array(result[:data]["transactions"]).each do |raw|
          attrs = TransactionAttributes.from_api(raw)
          attribution = AttributeTransaction.call(partner_user_ref: attrs[:partner_user_ref])
          if attribution[:status] == :ok
            validation = ValidateSessionPurchase.call(transaction_attrs: attrs, session: attribution[:data])
            unless validation[:status] == :ok
              skipped += 1
              next
            end
            tx = OnrampTransaction.upsert_from_payload(attrs.merge(attribution[:data].slice(:user, :account, :sandbox)))
            tx.credit_balance! if tx.success?
            synced += 1
          else
            skipped += 1
          end
        end

        page_key = result[:data]["next_page_key"].presence || result[:data]["nextPageKey"].presence
        break unless page_key
      end

      ok({ synced: synced, skipped: skipped })
    end

    private

    def fetch_page(page_key)
      params = { page_size: 100, start_date: @start_date.to_s, end_date: @end_date.to_s }
      params[:page_key] = page_key if page_key.present?
      Client.new(user: @user).get(PATH, service: "transactions", params: params)
    end
  end
end

# frozen_string_literal: true

module Coinbase
  # Normalizes the two Coinbase transaction shapes into one attribute hash
  # for OnrampTransaction.upsert_from_payload:
  #
  # - Webhook events: flat camelCase JSON ("transactionId", "purchaseAmount": {"value", "currency"}, ...)
  # - Transactions API: snake_case objects ("transaction_id", "purchase_amount": {"value", "currency"}, ...)
  #
  # Money fields arrive as strings and are parsed with BigDecimal.
  class TransactionAttributes
    ZERO_TIME_YEAR = 1

    class << self
      def from_webhook(payload)
        p = payload.with_indifferent_access
        {
          transaction_id: p[:transactionId],
          partner_user_ref: p[:partnerUserRef],
          status: map_status(p[:status]),
          status_raw: p[:status],
          event_type: p[:eventType],
          purchase_currency: p[:purchaseCurrency],
          purchase_network: p[:purchaseNetwork],
          purchase_amount: amount(p[:purchaseAmount]),
          payment_currency: p.dig(:paymentTotal, :currency) || p.dig(:paymentSubtotal, :currency),
          payment_subtotal: amount(p[:paymentSubtotal]),
          payment_total: amount(p[:paymentTotal]),
          payment_total_usd: amount(p[:paymentTotalUsd]),
          coinbase_fee: amount(p[:coinbaseFee]),
          network_fee: amount(p[:networkFee]),
          exchange_rate: amount(p[:exchangeRate]),
          payment_method: p[:paymentMethod],
          country: p[:country],
          tx_hash: tx_hash(p[:txHash]),
          wallet_address: p[:walletAddress],
          user_type: p[:userType],
          coinbase_user_id: p[:userId],
          remote_created_at: time(p[:createdAt]),
          remote_completed_at: time(p[:completedAt]),
          payload: p.to_h
        }.compact
      end

      def from_api(hash)
        p = hash.with_indifferent_access
        {
          transaction_id: p[:transaction_id],
          partner_user_ref: p[:partner_user_ref],
          status: map_status(p[:status]),
          status_raw: p[:status],
          purchase_currency: p[:purchase_currency],
          purchase_network: p[:purchase_network],
          purchase_amount: amount(p[:purchase_amount]),
          payment_currency: p.dig(:payment_total, :currency) || p.dig(:payment_subtotal, :currency),
          payment_subtotal: amount(p[:payment_subtotal]),
          payment_total: amount(p[:payment_total]),
          payment_total_usd: amount(p[:payment_total_usd]),
          coinbase_fee: amount(p[:coinbase_fee]),
          network_fee: amount(p[:network_fee]),
          exchange_rate: amount(p[:exchange_rate]),
          payment_method: p[:payment_method],
          country: p[:country],
          tx_hash: tx_hash(p[:tx_hash]),
          wallet_address: p[:wallet_address],
          coinbase_user_id: p[:user_id],
          remote_created_at: time(p[:created_at]),
          remote_completed_at: time(p[:completed_at]),
          payload: p.to_h
        }.compact
      end

      private

      def map_status(raw)
        OnrampTransaction::STATUSES.fetch(raw, :in_progress)
      end

      # { "value" => "5.07", "currency" => "USD" } -> BigDecimal; nil-safe.
      def amount(field)
        value = field.is_a?(Hash) ? field.with_indifferent_access[:value] : field
        value.present? ? BigDecimal(value.to_s) : nil
      rescue ArgumentError
        nil
      end

      def tx_hash(value)
        value.presence_in([ nil, "0x" ]) ? nil : value
      end

      # Coinbase sends "0001-01-01T00:00:00Z" for unset timestamps.
      def time(value)
        return nil if value.blank?

        parsed = Time.iso8601(value.to_s)
        parsed.year <= ZERO_TIME_YEAR ? nil : parsed
      rescue ArgumentError
        nil
      end
    end
  end
end

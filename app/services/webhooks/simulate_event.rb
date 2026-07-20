# frozen_string_literal: true

require "faraday"
require "openssl"

module Webhooks
  # Builds a sample Coinbase webhook payload (shape straight from the docs),
  # signs it with the current v1 webhook scheme and POSTs it to
  # our own /webhooks/coinbase endpoint. Exercises the whole pipeline without
  # a CDP subscription or a tunnel.
  class SimulateEvent < ApplicationService
    OPEN_TIMEOUT = 5
    TIMEOUT = 15

    STATUSES = %w[
      ONRAMP_TRANSACTION_STATUS_IN_PROGRESS
      ONRAMP_TRANSACTION_STATUS_SUCCESS
      ONRAMP_TRANSACTION_STATUS_FAILED
    ].freeze

    def initialize(user:, event_type:, status:, amount:, asset:, target_url:)
      @user = user
      @event_type = event_type.presence_in(WebhookEvent::ONRAMP_EVENT_TYPES) || "onramp.transaction.updated"
      @status = status.presence_in(STATUSES) || STATUSES.first
      @amount = amount.to_d.positive? ? amount.to_d : BigDecimal("100")
      @asset = asset.presence || "USDC"
      @target_url = target_url
    end

    def call
      return error("webhook secret is not configured") unless Rails.configuration.x.onramp.webhooks_configured?

      body = payload.to_json
      response = post(body)
      ok({ http_status: response.status, event_id: @event_id })
    rescue StandardError => e
      error("#{e.class}: #{e.message}")
    end

    private

    def payload
      completed = @status == "ONRAMP_TRANSACTION_STATUS_SUCCESS"
      subtotal = (@amount / BigDecimal("1.04")).round(2) # plausible fee split
      {
        eventType: @event_type,
        transactionId: transaction_id,
        status: @status,
        type: "ONRAMP_TRANSACTION_TYPE_BUY_AND_SEND",
        userType: "USER_TYPE_GUEST",
        userId: Digest::SHA256.hexdigest(@user.id.to_s)[0, 32],
        partnerUserRef: partner_user_ref,
        walletAddress: @user.account.wallet,
        purchaseCurrency: @asset,
        purchaseNetwork: "base",
        purchaseAmount: { currency: @asset, value: subtotal.to_s("F") },
        paymentSubtotal: { currency: "USD", value: subtotal.to_s("F") },
        paymentTotal: { currency: "USD", value: @amount.to_s("F") },
        paymentTotalUsd: { currency: "USD", value: @amount.to_s("F") },
        coinbaseFee: { currency: "USD", value: (@amount - subtotal - BigDecimal("0.19")).to_s("F") },
        networkFee: { currency: "USD", value: "0.19" },
        exchangeRate: { currency: @asset, value: "1" },
        paymentMethod: "CARD",
        country: "US",
        txHash: completed ? "0x#{SecureRandom.hex(32)}" : "0x",
        createdAt: 1.minute.ago.iso8601,
        completedAt: completed ? Time.current.iso8601 : "0001-01-01T00:00:00Z"
      }
    end

    # Success/failure simulations reuse the user's latest in-progress
    # transaction (if any) so status transitions are tested too.
    def transaction_id
      if @status != "ONRAMP_TRANSACTION_STATUS_IN_PROGRESS"
        existing = @user.onramp_transactions.in_progress.where(purchase_currency: @asset).recent.first
        return existing.transaction_id if existing
      end
      SecureRandom.uuid
    end

    def partner_user_ref
      @partner_user_ref ||= begin
        session = @user.onramp_sessions.recent.find do |candidate|
          candidate.assets.include?(@asset) && candidate.blockchains.include?("base")
        end
        session ||= @user.onramp_sessions.create!(
          partner_user_ref: "u#{@user.id}-#{SecureRandom.alphanumeric(8)}",
          token: "simulated",
          client_ip: "127.0.0.1",
          wallet_address: @user.account.wallet,
          blockchains: [ "base" ],
          assets: [ @asset ],
          sandbox: true,
          params: { "simulated" => true },
          expires_at: 5.minutes.from_now
        )
        session.partner_user_ref
      end
    end

    def post(body)
      timestamp = Time.now.to_i
      @event_id = SecureRandom.uuid
      signed_headers = "content-type x-hook0-id"
      header_values = "application/json.#{@event_id}"
      signature = OpenSSL::HMAC.hexdigest(
        "SHA256", Rails.configuration.x.onramp.webhook_secret,
        "#{timestamp}.#{signed_headers}.#{header_values}.#{body}"
      )

      Faraday.new do |connection|
        connection.options.open_timeout = OPEN_TIMEOUT
        connection.options.timeout = TIMEOUT
        connection.adapter Faraday.default_adapter
      end.post(@target_url, body) do |request|
        request.headers["Content-Type"] = "application/json"
        request.headers["X-Hook0-Id"] = @event_id
        request.headers["X-Event-Type"] = @event_type
        request.headers[VerifySignature::SIGNATURE_HEADER] = "t=#{timestamp},h=#{signed_headers},v1=#{signature}"
      end
    end
  end
end

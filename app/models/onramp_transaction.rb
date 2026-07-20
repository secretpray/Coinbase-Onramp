# frozen_string_literal: true

# A Coinbase Onramp transaction, built from webhook events and/or the
# Transactions API. Upserted idempotently by +transaction_id+.
#
# Status mapping from the Coinbase enum:
#   ONRAMP_TRANSACTION_STATUS_IN_PROGRESS -> in_progress
#   ONRAMP_TRANSACTION_STATUS_SUCCESS     -> success
#   ONRAMP_TRANSACTION_STATUS_FAILED      -> failed
class OnrampTransaction < ApplicationRecord
  STATUSES = {
    "ONRAMP_TRANSACTION_STATUS_IN_PROGRESS" => :in_progress,
    "ONRAMP_TRANSACTION_STATUS_SUCCESS" => :success,
    "ONRAMP_TRANSACTION_STATUS_FAILED" => :failed
  }.freeze

  belongs_to :user
  belongs_to :account
  has_many :webhook_events, dependent: :nullify

  enum :status, { in_progress: 0, success: 1, failed: 2 }, default: :in_progress, scopes: true

  validates :transaction_id, presence: true, uniqueness: true

  scope :recent, -> { order(created_at: :desc) }
  scope :for_ref, ->(ref) { where(partner_user_ref: ref) }

  # Idempotent upsert from a normalized attribute hash (see
  # Webhooks::ProcessEvent and Coinbase::TransactionsSync). Always returns the
  # record; does not touch +balance_credited+.
  def self.upsert_from_payload(attrs)
    transaction do
      tx = lock.find_or_initialize_by(transaction_id: attrs.fetch(:transaction_id))
      return tx if tx.persisted? && tx.rejects_update?(attrs)

      tx.assign_attributes(attrs)
      tx.save!
      tx
    end
  end

  # Credits the account balance with the USD value of the purchase exactly
  # once. Returns true when the credit was applied by this call.
  def credit_balance!
    return false unless success?
    return false if balance_credited?

    # The demo ledger is denominated in USD. Never treat a non-USD payment
    # total as USD just because Coinbase omitted the normalized amount.
    return false if payment_total_usd.blank?

    amount = payment_total_usd

    transaction do
      lock!
      return false if balance_credited?

      account.lock!
      account.update!(balance: account.balance + amount)
      update!(balance_credited: true)
    end
    true
  end

  def status_badge_variant
    { "in_progress" => :warning, "success" => :success, "failed" => :destructive }[status]
  end

  def rejects_update?(attrs)
    incoming_status = attrs[:status].to_s
    return true if terminal? && incoming_status.present? && incoming_status != status

    incoming_time = attrs[:remote_completed_at] || attrs[:remote_created_at]
    stored_time = remote_completed_at || remote_created_at
    incoming_time.present? && stored_time.present? && incoming_time < stored_time
  end

  def terminal?
    success? || failed?
  end
end

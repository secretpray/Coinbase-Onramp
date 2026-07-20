# frozen_string_literal: true

# Cube-compatible billing Account, 1:1 with User.
#
# +token+   - random hex token (Bearer token for the external API in Cube).
# +wallet+  - destination wallet address used for Onramp purchases. In Cube it
#             is assigned by the external Octa backend; here we auto-generate a
#             valid placeholder ETH address that the user can replace. It never
#             represents a wallet we control and is therefore sandbox-only.
# +balance+ - DEMO LEDGER: cumulative USD equivalent of successful Onramp
#             purchases credited by webhook processing. In Cube the balance is
#             maintained by the external blockchain indexer instead.
class Account < ApplicationRecord
  belongs_to :user
  has_many :onramp_transactions, dependent: :destroy

  before_validation :ensure_token, on: :create
  before_validation :ensure_wallet, on: :create
  before_validation :mark_user_supplied_wallet, if: :wallet_changed_by_user?

  validates :token, presence: true, uniqueness: true
  validates :wallet, uniqueness: true, allow_nil: true
  validate :wallet_address_valid, if: -> { wallet.present? }

  enum :wallet_source, { generated: 0, user_supplied: 1 }, default: :generated

  def ensure_token
    self.token ||= SecureRandom.hex(32)
  end

  # Generates a random, syntactically valid ETH address (20 random bytes).
  # Placeholder only - no corresponding private key exists.
  def ensure_wallet
    self.wallet ||= "0x#{SecureRandom.hex(20)}"
  end

  # Cube-style masked display: 0x1234...cdef
  def masked_wallet
    return nil if wallet.blank?

    "#{wallet.first(6)}...#{wallet.last(4)}"
  end

  def usable_for_real_onramp?
    user_supplied? && wallet.present?
  end

  private

  def wallet_address_valid
    return if AdequateCryptoAddress.valid?(wallet, :eth)

    errors.add(:wallet, :invalid_ethereum_address)
  end

  def wallet_changed_by_user?
    persisted? && will_save_change_to_wallet? && wallet.present?
  end

  def mark_user_supplied_wallet
    self.wallet_source = :user_supplied
  end
end

# frozen_string_literal: true

# Log of Coinbase Onramp session tokens minted for a user. Tokens are
# single-use and expire after 5 minutes; stored here (test app only) so the
# flow can be inspected and correlated with transactions via
# +partner_user_ref+.
class OnrampSession < ApplicationRecord
  belongs_to :user

  encrypts :token, :onramp_url

  validates :partner_user_ref, presence: true, uniqueness: true
  validates :token, presence: true
  validates :wallet_address, presence: true

  scope :recent, -> { order(created_at: :desc) }

  def expired?
    expires_at.present? && expires_at.past?
  end
end

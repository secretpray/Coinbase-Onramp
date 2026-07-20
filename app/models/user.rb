# frozen_string_literal: true

# Cube-compatible User model: devise auth, 1:1 account/profile, oauth accounts.
class User < ApplicationRecord
  include CallbackHelper

  devise :database_authenticatable, :registerable, :recoverable, :rememberable,
         :validatable, :confirmable, :trackable, :omniauthable,
         omniauth_providers: OauthAccount.available_providers

  has_one :account, dependent: :destroy
  has_one :user_profile, dependent: :destroy
  has_many :oauth_accounts, dependent: :destroy
  has_many :onramp_transactions, dependent: :destroy
  has_many :onramp_sessions, dependent: :destroy

  store_accessor :extra, :redirect_uri, :referer, :ref_user_id

  after_create :make_first_user_admin
  after_create_commit :after_create_action

  delegate :wallet, :balance, to: :account, allow_nil: true

  private

  def make_first_user_admin
    self.class.transaction do
      self.class.connection.execute("SELECT pg_advisory_xact_lock(7047201)")
      update_column(:admin, true) if self.class.count == 1
    end
  end
end

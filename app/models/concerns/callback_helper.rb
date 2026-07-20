# frozen_string_literal: true

# Mirrors Cube's CallbackHelper: provisions the billing account and profile
# right after the user record is created.
module CallbackHelper
  extend ActiveSupport::Concern

  private

  def after_create_action
    create_account
    create_profile
  end

  def create_account
    Account.create!(user: self)
  end

  def create_profile
    UserProfile.create!(user: self)
  end
end

# frozen_string_literal: true

# Edits the destination wallet address (Cube's masked-editing pattern).
class AccountsController < ApplicationController
  def edit
    @account = current_user.account
  end

  def update
    @account = current_user.account
    wallet = params.dig(:account, :wallet)&.strip

    if wallet.blank?
      @account.errors.add(:wallet, I18n.t("errors.wallet_required"))
      render :edit, status: :unprocessable_entity and return
    end

    if @account.update(wallet: wallet)
      redirect_to profile_path, notice: t("accounts.wallet_updated")
    else
      render :edit, status: :unprocessable_entity
    end
  end
end

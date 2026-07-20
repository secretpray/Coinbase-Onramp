# frozen_string_literal: true

class ProfilesController < ApplicationController
  def show
    @profile = current_user.user_profile
  end

  def update
    @profile = current_user.user_profile

    respond_to do |format|
      if @profile.update(profile_params)
        format.html { redirect_to profile_path, notice: t("flash.saved") }
        format.json { head :ok }
      else
        format.html { render :show, status: :unprocessable_entity }
        format.json { render json: { errors: @profile.errors.full_messages }, status: :unprocessable_entity }
      end
    end
  end

  private

  def profile_params
    params.require(:user_profile).permit(:locale, :theme, :timezone, :table_items_per_page)
  end
end

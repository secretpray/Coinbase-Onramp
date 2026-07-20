# frozen_string_literal: true

module Users
  # Handles OAuth sign-in for providers enabled via ONRAMP_* ENV credentials.
  # Creates/finds the user by email and links an OauthAccount (Cube pattern).
  class OmniauthCallbacksController < Devise::OmniauthCallbacksController
    def google_oauth2 = handle_omniauth
    def github = handle_omniauth

    def failure
      redirect_to new_user_session_path, alert: t("flash.oauth_failed")
    end

    private

    def handle_omniauth
      auth = request.env["omniauth.auth"]
      oauth_account = OauthAccount.find_by(provider: auth.provider, uid: auth.uid)

      if oauth_account
        sign_in_and_redirect oauth_account.user, event: :authentication
        return
      end

      user = User.find_or_initialize_by(email: auth.info.email.to_s.downcase)
      if user.new_record?
        user.password = Devise.friendly_token(32)
        user.skip_confirmation!
        user.save!
      end

      user.oauth_accounts.create!(
        provider: auth.provider, uid: auth.uid,
        access_token: auth.credentials&.token,
        refresh_token: auth.credentials&.refresh_token,
        expires_at: (Time.at(auth.credentials.expires_at) if auth.credentials&.expires_at),
        auth_data: ApiLog.sanitize(auth.to_h.except("credentials", :credentials))
      )

      sign_in_and_redirect user, event: :authentication
    end
  end
end

# frozen_string_literal: true

require "test_helper"

class ProfilesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in @user
  end

  test "persists the theme selected in preferences" do
    patch profile_path, params: { user_profile: { theme: "dark" } }

    assert_redirected_to profile_path
    assert_equal "dark", @user.user_profile.reload.theme
  end

  test "accepts theme changes made by the header control" do
    patch profile_path(format: :json), params: { user_profile: { theme: "light" } }, as: :json

    assert_response :success
    assert_equal "light", @user.user_profile.reload.theme
  end
end

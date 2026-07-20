# frozen_string_literal: true

require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "provisions account and profile after create (Cube CallbackHelper)" do
    user = User.create!(email: "fresh@example.com", password: "password123", confirmed_at: Time.current)

    assert user.account.present?
    assert user.user_profile.present?
    assert user.user_profile.system?
    assert_equal "en", user.user_profile.locale
    assert user.uid.present?
  end

  test "first user becomes admin, later users do not" do
    User.destroy_all
    first = User.create!(email: "first@example.com", password: "password123", confirmed_at: Time.current)
    second = User.create!(email: "second@example.com", password: "password123", confirmed_at: Time.current)

    assert first.reload.admin?
    assert_not second.reload.admin?
  end

  test "uid increments" do
    a = User.create!(email: "a@example.com", password: "password123", confirmed_at: Time.current)
    b = User.create!(email: "b@example.com", password: "password123", confirmed_at: Time.current)
    assert_equal a.uid + 1, b.uid
  end
end

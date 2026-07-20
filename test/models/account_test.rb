# frozen_string_literal: true

require "test_helper"

class AccountTest < ActiveSupport::TestCase
  test "generates a token and a valid ETH wallet on create" do
    user = User.create!(email: "new@example.com", password: "password123", confirmed_at: Time.current)
    account = user.account

    assert account.token.present?
    assert_match(/\A0x[a-f0-9]{40}\z/, account.wallet)
    assert AdequateCryptoAddress.valid?(account.wallet, :eth)
    assert account.generated?
    assert_not account.usable_for_real_onramp?
  end

  test "accepts a user-supplied checksummed address" do
    account = accounts(:one)
    account.wallet = "0xde0B295669a9FD93d5F28D9Ec85E40f4cb697BAe"
    assert account.valid?, account.errors.full_messages.to_sentence
    account.save!
    assert account.user_supplied?
    assert account.usable_for_real_onramp?
  end

  test "rejects an invalid address" do
    account = accounts(:one)
    account.wallet = "0xnotanaddress"
    assert_not account.valid?
    assert account.errors[:wallet].present?
  end

  test "rejects a broken checksum" do
    account = accounts(:one)
    account.wallet = "0xDE0B295669a9FD93d5F28D9Ec85E40f4cb697BAe" # wrong case mix
    assert_not account.valid?
  end

  test "masked_wallet shows edges only" do
    account = accounts(:one)
    assert_equal "0x1111...1111", account.masked_wallet
  end
end

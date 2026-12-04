require "rails_helper"

describe "What an account lacks, filled in where the citizen stands", type: :request do
  let(:user) { create(:user) }
  let(:entry) { { plz: "80331", birth_date: "27.03.1985" } }

  it "saves and leads back to the page the form stood on" do
    sign_in(user)

    patch update_missing_data_account_path, params: { missing_data: entry, return_to: "/polls/7" }

    expect(response).to redirect_to("/polls/7")
    expect(flash[:notice]).to eq I18n.t("custom.account.missing_data.saved")
    expect(user.reload.plz).to eq 80331
    expect(user.date_of_birth.to_date).to eq Date.new(1985, 3, 27)
  end

  it "leads nowhere but to a page of the platform" do
    sign_in(user)

    ["https://example.org/x", "//example.org/x", "/\\example.org", ""].each do |target|
      patch update_missing_data_account_path, params: { missing_data: { plz: "80331" }, return_to: target }

      expect(response).to redirect_to(account_path)
    end
  end

  it "answers the window on the page with what was wrong" do
    sign_in(user)

    patch update_missing_data_account_path, params: { missing_data: entry.merge(plz: "12") }, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body["errors"]).to eq [I18n.t("custom.account.missing_data.errors.plz")]
    expect(user.reload.plz).to be_nil
    expect(user.date_of_birth).to be_nil
  end

  it "answers the window on the page when it has saved" do
    sign_in(user)

    patch update_missing_data_account_path, params: { missing_data: entry }, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to eq("saved" => true)
    expect(user.reload.plz).to eq 80331
  end

  it "takes no other field of the account" do
    sign_in(user)

    patch update_missing_data_account_path,
          params: { missing_data: entry.merge(username: "Eve", gender: "female", verified_at: Time.current) }

    user.reload
    expect(user.username).not_to eq "Eve"
    expect(user.gender).to be_nil
    expect(user.verified_at).to be_nil
  end

  it "takes the name and the address from the window on the account" do
    sign_in(user)

    patch update_missing_data_account_path, as: :json, params: {
      missing_data: { first_name: "Anna", last_name: "Beispiel", street_name: "Am Markt", street_number: "7b",
                      city_name: "Musterstadt" }
    }

    expect(response.parsed_body).to eq("saved" => true)
    user.reload
    expect([user.first_name, user.last_name, user.city_name]).to eq %w[Anna Beispiel Musterstadt]
    expect([user.street_name, user.street_number, user.street_number_extension]).to eq ["Am Markt", "7", "b"]
  end

  describe "on an instance that checks accounts against the register of residents" do
    let(:rest) { { first_name: "Anna", last_name: "Beispiel", street_name: "Weg", street_number: "1", city_name: "Ort" } }

    before do
      Setting["feature.melderegister"] = "active"
      sign_in(user)
    end

    it "checks an account that has all its data now and keeps the area of the postcode" do
      area = create(:geozone, postal_codes: "80331")
      checked = false
      allow_any_instance_of(User).to receive(:reverify!) do |account|
        checked = true
        account.unverify!
      end

      patch update_missing_data_account_path, params: { missing_data: entry.merge(rest) }

      expect(checked).to be true
      expect(user.reload.geozone).to eq area
    end

    it "does not check while something is still missing" do
      expect_any_instance_of(User).not_to receive(:reverify!)

      patch update_missing_data_account_path, params: { missing_data: entry }

      expect(user.reload.plz).to eq 80331
    end

    it "leaves a verified account verified, with the checked data to the verification" do
      user.update_columns(verified_at: 2.days.ago)
      expect_any_instance_of(User).not_to receive(:reverify!)

      patch update_missing_data_account_path, params: { missing_data: entry.merge(rest) }

      user.reload
      expect(user.verified_at).to be_present
      expect(user.street_name).to eq "Weg"
      expect(user.plz).to be_nil
      expect(user.date_of_birth).to be_nil
    end
  end

  it "is not for a visitor who is not signed in" do
    patch update_missing_data_account_path, params: { missing_data: entry }

    expect(response).to redirect_to(new_user_session_path)
  end
end

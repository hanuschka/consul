require "rails_helper"

describe "Postcode and date of birth filled in where a citizen wants to take part", type: :request do
  let(:user) { create(:user) }
  let(:entry) { { plz: "80331", birth_day: "27", birth_month: "3", birth_year: "1985" } }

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

    patch update_missing_data_account_path, params: { missing_data: entry.merge(first_name: "Eve", verified_at: Time.current) }

    user.reload
    expect(user.first_name).to be_nil
    expect(user.verified_at).to be_nil
  end

  it "is not for a visitor who is not signed in" do
    patch update_missing_data_account_path, params: { missing_data: entry }

    expect(response).to redirect_to(new_user_session_path)
  end
end

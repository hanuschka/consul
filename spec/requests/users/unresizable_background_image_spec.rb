require "rails_helper"

describe "Stored background image that cannot be resized", type: :request do
  let(:person) { create(:user, show_in_users_overview: true) }

  before do
    Setting["extended_feature.general.users_overview_page"] = "active"
    person.background_image.attach(
      io: file_fixture("clippy.jpg").open, filename: "clippy.jpg", content_type: "image/jpeg"
    )
    person.background_image.blob.update_columns(content_type: "image/svg+xml", filename: "band.svg")
  end

  it "does not break the list of users" do
    get users_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(person.name)
    expect(response.body).not_to include("band.svg")
  end

  it "does not break the own account" do
    login_as(person)

    get account_path

    expect(response).to have_http_status(:ok)
  end

  it "does not block other changes of the account" do
    login_as(person)

    patch account_path, params: { account: { newsletter: "true" }}, xhr: true

    expect(response).to have_http_status(:ok)
  end
end

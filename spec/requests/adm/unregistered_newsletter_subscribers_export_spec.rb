require "rails_helper"

describe "Export of newsletter subscribers without an account in /adm", type: :request do
  before do
    UnregisteredNewsletterSubscriber.create!(email: "anna@example.org")
    UnregisteredNewsletterSubscriber.create!(email: "bernd@example.org", confirmed: true)
  end

  def export
    get adm_unregistered_newsletter_subscribers_path(format: :csv)
  end

  it "gives an administrator every subscriber, confirmed or not" do
    login_as(create(:administrator).user)

    export

    rows = CSV.parse(response.body, col_sep: ";", headers: true)
    expect(response.media_type).to eq "text/csv"
    expect(rows.headers).to eq ["Id", "Email", "Angelegt am"]
    expect(rows.map { |row| row["Email"] }).to contain_exactly("anna@example.org", "bernd@example.org")
  end

  it "leaves out addresses that were not confirmed within 14 days" do
    UnregisteredNewsletterSubscriber.create!(email: "bot@example.org", created_at: 15.days.ago)
    UnregisteredNewsletterSubscriber.create!(email: "early@example.org", confirmed: true, created_at: 1.year.ago)
    login_as(create(:administrator).user)

    export

    rows = CSV.parse(response.body, col_sep: ";", headers: true)
    expect(rows.map { |row| row["Email"] })
      .to contain_exactly("anna@example.org", "bernd@example.org", "early@example.org")

    get adm_unregistered_newsletter_subscribers_path

    expect(response.body).to include "anna@example.org"
    expect(response.body).not_to include "bot@example.org"
  end

  it "is refused to a projekt manager who manages all projekts" do
    login_as(create(:projekt_manager, :manage_all).user)

    export

    expect(response).to redirect_to(root_path)
    expect(response.body).not_to include "anna@example.org"
  end

  it "is refused to a citizen" do
    login_as(create(:user))

    export

    expect(response).to redirect_to(root_path)
    expect(response.body).not_to include "anna@example.org"
  end

  it "gives a signed-out visitor no data" do
    export

    expect(response.body).not_to include "anna@example.org"
  end
end

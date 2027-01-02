require "rails_helper"

describe "The homepage newsletter card", type: :request do
  let(:guest) do
    User.create!(
      username: "guest_#{SecureRandom.uuid}",
      email: "guest_#{SecureRandom.uuid}@example.com",
      password: "Guest1!#{SecureRandom.alphanumeric(12)}",
      guest: true,
      confirmed_at: Time.current,
      terms_data_protection: true,
      terms_general: true
    )
  end

  # Sprockets compiles the layout's stylesheets on a concurrent-ruby worker thread, where libsass
  # blows the smaller stack and raises "Internal Error: Not enough space".
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    set_setting("welcomepage.newsletter_subscription", true)
  end

  it "offers the subscribe form to a visitor who is not signed in" do
    get root_path

    expect(response.body).to include("newsletter-subscribtion-form")
  end

  # auto_sign_in_guest_for creates a guest on any projekt phase whose user_status is "guest", so
  # current_user is present for a visitor who never signed in — which used to flip this card to the
  # account toggle.
  it "still offers the form to a guest, rather than the account toggle" do
    allow_any_instance_of(ApplicationController).to receive(:current_user).and_return(guest)

    get root_path

    expect(response.body).to include("newsletter-subscribtion-form")
  end

  it "shows the account toggle to a signed-in user" do
    login_as(create(:user, newsletter: true))

    get root_path

    expect(response.body).not_to include("newsletter-subscribtion-form")
  end
end

describe "The homepage users card", type: :request do
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    set_setting("welcomepage.usage_stats", true)
    create_list(:user, 4)
  end

  it "shows three circles and a sentence with the number of people" do
    get root_path

    page = Capybara.string(response.body)
    count = User.actual.size

    expect(page).to have_css(".homepage-users-list .sidebar-users-list--image", count: 3)
    expect(page).to have_css(".homepage-users-list--summary strong", text: count.to_s)
    expect(page).not_to have_css(".sidebar-users-list--count")
  end

  def shown_profiles
    links = Capybara.string(response.body).all(".homepage-users-list .sidebar-users-list--image")
    links.map { |link| link[:href] }
  end

  it "replaces an account that opted out of the overview of users with the next newest one" do
    users = User.actual.order(:id).last(4)
    users.last.update!(show_in_users_overview: false)

    get root_path

    expect(shown_profiles).to match_array(users.first(3).map { |user| user_path(user) })
    expect(Capybara.string(response.body))
      .to have_css(".homepage-users-list--summary strong", text: User.actual.size.to_s)
  end

  it "leaves out guests and accounts that are unconfirmed or blocked" do
    newest = User.actual.order(:id).last(3)
    create(:user, guest: true)
    create(:user, confirmed_at: nil)
    create(:user).block

    get root_path

    expect(shown_profiles).to match_array(newest.map { |user| user_path(user) })
  end

  it "shows only the sentence when every account opted out" do
    User.update_all(show_in_users_overview: false)

    get root_path

    page = Capybara.string(response.body)
    expect(page).not_to have_css(".sidebar-users-list")
    expect(page).to have_css(".homepage-users-list--summary strong", text: User.actual.size.to_s)
  end

  it "links the sentence to the overview of users when that page is on" do
    set_setting("extended_feature.general.users_overview_page", true)

    get root_path

    expect(Capybara.string(response.body)).to have_css("a.homepage-users-list--summary[href='#{users_path}']")
  end

  it "keeps the sentence as plain text when the overview of users is off" do
    set_setting("extended_feature.general.users_overview_page", nil)

    get root_path

    page = Capybara.string(response.body)
    expect(page).to have_css("span.homepage-users-list--summary")
    expect(page).not_to have_css("a.homepage-users-list--summary")
  end
end

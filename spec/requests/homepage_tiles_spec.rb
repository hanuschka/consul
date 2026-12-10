require "rails_helper"

describe "Homepage tiles and sidebar", type: :request do
  # Sprockets compiles the layout's stylesheets on a concurrent-ruby worker thread, where libsass
  # blows the smaller stack and raises "Internal Error: Not enough space".
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
  end

  describe "the tile of the user's own activity" do
    let(:user) { create(:user) }

    before do
      SiteCustomization::ContentCard.get_or_create_for_homepage
      SiteCustomization::ContentCard.homepage.where.not(kind: "latest_user_activity").update_all(active: false)
      SiteCustomization::ContentCard.homepage.where(kind: "latest_user_activity").update_all(active: true)
      create(:proposal, author: user)
      login_as(user)
    end

    it "has the shared head with the link to the account and no switch between cards and rows" do
      get root_path

      page = Capybara.string(response.body)

      expect(page).to have_css("#latest-activity section.home-tile .home-tile--head h2.home-tile--title")
      expect(page).to have_css("#latest-activity a.home-tile--more[href='#{account_path}']")
      expect(page).not_to have_css("#latest-activity .resources-list--switch-view-button")
      expect(page).not_to have_css("#latest-activity .items-list-line-divider")
      expect(page).not_to have_css("#latest-activity .resources-list--bottom-content")
    end

    it "keeps its cards when the overview pages are set to rows" do
      get root_path, headers: { "Cookie" => "wide_resources=true" }

      page = Capybara.string(response.body)

      expect(page).to have_css("#latest-activity .resources-list")
      expect(page).not_to have_css("#latest-activity .resources-list.-wide")
    end
  end

  describe "the tile of the events" do
    before do
      SiteCustomization::ContentCard.get_or_create_for_homepage
      SiteCustomization::ContentCard.homepage.where.not(kind: "events").update_all(active: false)
      SiteCustomization::ContentCard.homepage.where(kind: "events").update_all(active: true)
    end

    it "shows the events in their short form, each leading to its page" do
      phase = ProjektPhase::EventPhase.create!(projekt: create(:projekt), active: true)
      phase.settings.find_or_initialize_by(key: "feature.general.show_on_home_page").update!(value: "active")
      event = create(:projekt_event, projekt_phase: phase, title: "Walk through the park",
                                     datetime: 1.week.from_now, registration_enabled: true, max_attendees: 12)

      get root_path

      page = Capybara.string(response.body)

      expect(page).to have_css("ul.dt-event-shorts li.dt-event-short h3 a[href='/events/#{event.id}']",
                               text: "Walk through the park")
      expect(page).to have_css("li.dt-event-short .dt-event-status[data-kind='spots']")
      expect(page).not_to have_css("li.dt-event-short form")
      expect(page).not_to have_css(".home-event")
    end

    it "shows the events in the order an admin has given them, up to the tile's limit" do
      phase = ProjektPhase::EventPhase.create!(projekt: create(:projekt), active: true)
      phase.settings.find_or_initialize_by(key: "feature.general.show_on_home_page").update!(value: "active")
      events = [["Early", 1.week], ["Middle", 2.weeks], ["Late", 3.weeks]].map do |title, distance|
        create(:projekt_event, projekt_phase: phase, title: title, datetime: distance.from_now)
      end
      SiteCustomization::ContentCard.homepage.find_by!(kind: "events")
                                    .update!(item_order: [events.last.id, events.first.id, events.second.id],
                                             limit: 2)

      get root_path

      shown = Capybara.string(response.body).all("ul.dt-event-shorts li.dt-event-short h3")
                      .map { |heading| heading.text.strip }

      expect(shown).to eq(%w[Late Early])
    end
  end

  describe "the tile of the projects" do
    before do
      SiteCustomization::ContentCard.get_or_create_for_homepage
      SiteCustomization::ContentCard.homepage.where.not(kind: "active_projekts").update_all(active: false)
      SiteCustomization::ContentCard.homepage.where(kind: "active_projekts").update_all(active: true)
    end

    it "shows the project an admin moved to the top first, followed by the next ones up to the limit" do
      projekts = %w[Alpha Beta Gamma Delta Epsilon].map do |name|
        create(:projekt, name: name, show_in_homepage: true)
      end
      SiteCustomization::ContentCard.homepage.find_by!(kind: "active_projekts")
                                    .update!(item_order: [projekts.last.id] + projekts.first(4).map(&:id))

      get root_path

      tile = Capybara.string(response.body).find("section.home-tile.-projekts").text

      expect(tile.index("Epsilon")).to be < tile.index("Alpha")
      expect(tile.index("Alpha")).to be < tile.index("Beta")
      expect(tile).not_to include("Gamma")
      expect(tile).not_to include("Delta")
    end
  end

  describe "the newsletter card" do
    before { set_setting("welcomepage.newsletter_subscription", true) }

    it "gives a visitor a named field above the button" do
      get root_path

      page = Capybara.string(response.body)
      form = page.find("aside.home-sidebar #newsletter-subscribtion-form.newsletter-subscription form")

      expect(form).to have_css("label[for='newsletter_subscription_email']", text: User.human_attribute_name(:email))
      expect(form).to have_css("input#newsletter_subscription_email[autocomplete='email']")
      expect(form).to have_css("input[type='submit']")
    end

    it "names the switch of a signed-in user" do
      user = create(:user)
      user.update_column(:newsletter, true)
      login_as(user)

      get root_path

      page = Capybara.string(response.body)
      label = I18n.t("custom.welcome.sidebar.newsletter.switch_label")

      expect(page).to have_css(".home-newsletter-switch button[aria-pressed='true'][aria-label='#{label}']")
      expect(page).to have_css(".home-newsletter-switch--label[aria-hidden='true']", text: label)
      expect(page).to have_css(".home-newsletter-description", text: I18n.t("custom.welcome.sidebar.newsletter.description"))
    end
  end

  describe "the information card" do
    it "stands once, in the sidebar, which a phone shows below the main column" do
      create(:site_customization_content_block,
             name: "custom", key: "home_page_sidebar",
             locale: SiteCustomization::ContentBlock.canonical_locale, body: "<p>Rathaus, Zimmer 12</p>")

      get root_path

      page = Capybara.string(response.body)

      expect(page).to have_css("#home_page_sidebar", count: 1)
      expect(page).to have_css("aside.home-sidebar .sidebar-card #home_page_sidebar", text: "Rathaus, Zimmer 12")
      expect(page).not_to have_css(".main-column #home_page_sidebar")
      expect(page).not_to have_css("aside.home-sidebar .hide-on-small-tablet #home_page_sidebar")
    end
  end
end

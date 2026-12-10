require "rails_helper"

# A list without entries shows one card (Resources::List::EmptyComponent), the same on
# every list. It knows two cases: nothing is there yet (with the button that creates an
# entry, where somebody may create one) and nothing matches the search or the filters
# (with the way back to the whole list). The help blocks that stood under the lists are gone.
describe "Empty lists", type: :request do
  include_context "with every process switched on"

  def page
    Nokogiri::HTML(response.body)
  end

  def cards
    page.css(".js-list-empty")
  end

  def card
    cards.first
  end

  def title
    card.at_css(".list-empty--title").text.strip
  end

  def sentence
    card.at_css(".list-empty--text")&.text&.strip
  end

  def reset
    card.at_css("a.js-list-empty-reset")
  end

  def texts(kind)
    I18n.t("custom.empty_states.kinds.#{kind}")
  end

  describe "the list of proposals" do
    it "says that nothing is there yet, without a way back and without a heading" do
      get proposals_path

      expect(cards.size).to eq 1
      expect(title).to eq texts(:contributions)[:title]
      expect(sentence).to eq texts(:contributions)[:text]
      expect(reset).to be_nil
      expect(card.css("h1, h2, h3, h4, h5, h6")).to be_empty
      expect(card.at_css(".list-empty--icon")["aria-hidden"]).to eq "true"
    end

    it "says that nothing matches and leads back to the whole list, keeping the sorting" do
      get proposals_path(search: "qqzzxx", order: "created_at")

      expect(title).to eq texts(:contributions)[:no_matches_title]
      expect(sentence).to eq I18n.t("custom.empty_states.no_matches_text")
      expect(reset["href"]).to eq proposals_path(order: "created_at")
      expect(reset.text.strip).to eq I18n.t("custom.empty_states.reset")
      expect(reset["data-remote"]).to be_nil
    end

    it "does not take the sorting alone for a selection" do
      get proposals_path(order: "created_at")

      expect(title).to eq texts(:contributions)[:title]
      expect(reset).to be_nil
    end

    it "names its title for the announcement after the list was exchanged" do
      get proposals_path(search: "qqzzxx")

      expect(card["data-list-refresh-empty"]).to eq texts(:contributions)[:no_matches_title]
      expect(card.ancestors(".js-resources-list--body")).not_to be_empty
    end

    it "shows no card above a filled list" do
      create(:proposal)

      get proposals_path

      expect(cards).to be_empty
    end
  end

  describe "the other lists" do
    it "name what they list" do
      {
        polls_path => :polls,
        projekts_path => :projekts,
        deficiency_reports_path => :reports,
        ideas_path => :contributions,
        municipal_plans_path => :plans,
        archive_municipal_plans_path => :plans_archive,
        offers_path => :offers,
        projekt_events_path => :events
      }.each do |path, kind|
        get path

        expect(response).to have_http_status(:ok), "#{path} answered #{response.status}"
        expect(cards.size).to eq(1), "#{path} shows #{cards.size} cards"
        expect(title).to eq(texts(kind)[:title]), "#{path} says #{title}"
        expect(reset).to be_nil, "#{path} offers a way back"
      end
    end

    it "lead back from a search without hits" do
      {
        polls_path => :polls,
        projekts_path => :projekts,
        deficiency_reports_path => :reports,
        ideas_path => :contributions,
        municipal_plans_path => :plans,
        offers_path => :offers
      }.each do |path, kind|
        get path, params: { search: "qqzzxx" }

        expect(title).to eq(texts(kind)[:no_matches_title]), "#{path} says #{title}"
        expect(reset["href"]).to eq(path), "#{path} leads back to #{reset["href"]}"
      end
    end

    it "take a chosen status of the polls for a selection" do
      get polls_path(filter: "expired")

      expect(title).to eq texts(:polls)[:no_matches_title]
      expect(reset["href"]).to eq polls_path
    end

    it "take every tab of the events but the first for a selection" do
      get projekt_events_path(filter: "incoming")

      expect(title).to eq texts(:events)[:title]

      get projekt_events_path(filter: "past")

      expect(title).to eq texts(:events)[:no_matches_title]
      expect(reset["href"]).to eq projekt_events_path
    end
  end

  describe "the button that creates an entry" do
    it "stands in the empty list of reports while reports can be handed in" do
      set_setting("deficiency_reports.show_create_report_button", "active")

      get deficiency_reports_path

      expect(card.at_css(".list-empty--action a.button")["href"]).to eq new_deficiency_report_path
    end

    it "is missing while reports cannot be handed in, and after a search" do
      set_setting("deficiency_reports.show_create_report_button", "")

      get deficiency_reports_path

      expect(card.at_css(".list-empty--action")).to be_nil

      set_setting("deficiency_reports.show_create_report_button", "active")

      get deficiency_reports_path(search: "qqzzxx")

      expect(card.at_css(".list-empty--action")).to be_nil
      expect(reset).to be_present
    end

    it "stands in the empty list of offers only for whoever may add one" do
      get offers_path

      expect(card.at_css(".list-empty--action")).to be_nil

      sign_in(create(:administrator).user)

      get offers_path

      expect(card.at_css(".list-empty--action a.button")["href"]).to eq new_offer_path
    end
  end

  describe "inside a phase tab of a project page" do
    include_context "with a projekt of every phase type"

    let(:slug) { projekt.page.slug }
    let(:phase) { phases["ProposalPhase"] }

    it "offers the button of the phase in the empty list" do
      get page_path(slug, projekt_phase_id: phase.id)

      expect(title).to eq texts(:contributions)[:title]
      expect(card.at_css(".list-empty--action a.new-resource-button")).to be_present
    end

    it "leads back by reloading the tab, the address bar gets the whole page" do
      get page_path(slug, projekt_phase_id: phase.id, search: "qqzzxx", order: "newest")

      expect(title).to eq texts(:contributions)[:no_matches_title]
      expect(card.at_css(".list-empty--action")).to be_nil
      expect(reset["data-remote"]).to eq "true"
      expect(reset["class"]).to include("js-remote-link-push-state")
      expect(reset["href"]).to eq projekt_phase_footer_tab_page_path(projekt.page, phase.id,
                                                                    order: "newest", keep_scroll: true)
      expect(reset["data-footer-tab-back-url"]).to eq page_path(slug, projekt_phase_id: phase.id, order: "newest")
    end

    it "says it in the tab that is asked for alone, too" do
      get projekt_phase_footer_tab_page_path(slug, phase.id, format: :js), xhr: true, params: { search: "qqzzxx" }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(texts(:contributions)[:no_matches_title])
      expect(response.body).to include("js-list-empty-reset")
    end
  end

  describe "the activity of an account" do
    let(:user) { create(:user) }

    it "keeps its heading on the own account and speaks to the person" do
      sign_in(user)

      get account_path

      activity = page.at_css(".new-public-activity")

      expect(activity.at_css("h2.resources-list--title").text.strip).to eq I18n.t("custom.users.my_activity")
      expect(activity.at_css(".list-empty--title").text.strip).to eq texts(:activity)[:title]
      expect(activity.at_css(".list-empty--text").text.strip).to eq texts(:activity)[:text]
      expect(activity.css(".callout")).to be_empty
      expect(activity.at_css(".js-resources-list")).to be_nil
    end

    it "describes the profile of somebody else without a sentence" do
      user.update_columns(public_activity: true)
      sign_in(create(:user))

      get user_path(user)

      activity = page.at_css(".new-public-activity")

      expect(activity.at_css("h2.resources-list--title").text.strip).to eq I18n.t("custom.users.activity_of", name: user.name)
      expect(activity.at_css(".list-empty--title").text.strip).to eq texts(:public_activity)[:title]
      expect(activity.at_css(".list-empty--text")).to be_nil
      expect(activity.css(".callout")).to be_empty
    end
  end

  describe "the help blocks under the lists" do
    it "are not shown any more, whatever a municipality has written into them" do
      %w[proposals polls deficiency_reports].each do |name|
        %w[de en].each do |locale|
          SiteCustomization::ContentBlock.find_or_initialize_by(name: "custom", locale: locale, key: "#{name}_help")
                                         .update!(body: "<p>Old help text of #{name}</p>")
        end
      end

      [proposals_path, polls_path, deficiency_reports_path].each do |path|
        get path

        expect(response.body).not_to include("Old help text"), "#{path} shows the help block"
        expect(page.at_css("#section_help")).to be_nil
      end
    end

    it "are not created by the seeds any more" do
      seeds = Rails.root.join("db/content_blocks.rb").read

      expect(seeds).not_to match(/(proposals|polls|debates|deficiency_reports)_help/)
    end
  end
end

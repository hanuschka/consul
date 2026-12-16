require "rails_helper"

describe "The side column of a project page", type: :request do
  let(:projekt) { create(:projekt, order_number: 1) }

  # Sprockets compiles the layout's stylesheets on a concurrent-ruby worker thread, where libsass
  # blows the smaller stack and raises "Internal Error: Not enough space".
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def sidebar_of(a_projekt)
    get page_path(a_projekt.page.slug)

    expect(response).to have_http_status(:ok)
    Nokogiri::HTML(response.body).at_css("aside.sidebar")
  end

  describe "the related projects" do
    it "are left out where there is no project above and none below" do
      expect(sidebar_of(projekt).at_css(".projekt-sidebar-related")).to be_nil
    end

    it "are a tree from the top project down, with the open project marked" do
      child = create(:projekt, parent: projekt, order_number: 1)

      card = sidebar_of(projekt).at_css(".projekt-sidebar-related")

      expect(card.at_css(".sidebar-card--title-text").text.strip).to eq I18n.t("custom.projekts.page.sidebar.navigator.title")
      expect(card.css("li.projekt-navigator > a").map { |link| link.text.strip }).to eq [projekt.page.title, child.page.title]

      current = card.css("a[aria-current='page']")
      expect(current.size).to eq 1
      expect(current.first.text.strip).to eq projekt.page.title
      expect(current.first.parent[:class]).to include("current-projekt")
    end

    it "show the project above on the page of a project below" do
      child = create(:projekt, parent: projekt, order_number: 1)

      card = sidebar_of(child).at_css(".projekt-sidebar-related")

      expect(card.at_css("li.projekt-navigator > a").text.strip).to eq projekt.page.title
      expect(card.at_css("a[aria-current='page']").text.strip).to eq child.page.title
    end

    it "do not count a project below that is not activated" do
      create(:projekt, :deactivated, parent: projekt, order_number: 1)

      expect(sidebar_of(projekt).at_css(".projekt-sidebar-related")).to be_nil
    end
  end

  describe "subscribing to the project" do
    it "is a switch with its name and one sentence for a signed-in user" do
      login_as(create(:user))

      card = sidebar_of(projekt).at_css(".sidebar-projekt-subscription")
      switch = card.at_css("button[role='switch']")

      expect(switch["aria-checked"]).to eq "false"
      expect(card.at_css("label[for='#{switch[:id]}']").text.strip).to eq I18n.t("custom.projekts.page.sidebar.projekt_subscription.switch_label")
      expect(card.css(".sidebar-projekt-subscription--hint").size).to eq 1
      expect(card.at_css(".sidebar-projekt-subscription--sign-in")).to be_nil
    end

    it "asks a visitor to sign in and shows no switch" do
      card = sidebar_of(projekt).at_css(".sidebar-projekt-subscription")

      expect(card.at_css("button[role='switch']")).to be_nil
      expect(card.at_css(".sidebar-projekt-subscription--sign-in a")[:href]).to eq new_user_session_path
    end
  end

  describe "the map" do
    it "comes with a button for the larger view that the page script shows, and with knobs for the keyboard" do
      sidebar = sidebar_of(projekt)
      button = sidebar.at_css("button.js-sidebar-map-larger")

      expect(button.text.strip).to eq I18n.t("custom.map.expand")
      expect(button["aria-expanded"]).to eq "false"
      expect(button.key?("hidden")).to be true
      expect(button.parent.at_css(".sidebar-projekt-map .map_location")["data-keyboard-controls"]).to eq "true"
    end
  end

  describe "taking part" do
    before { projekt.projekt_phases.destroy_all }

    it "says until when, where the phase that runs has a last day" do
      create(:proposal_phase, projekt: projekt, active: true, start_date: 1.week.ago, end_date: Date.new(2099, 2, 1))

      deadline = sidebar_of(projekt).at_css(".projekt-sidebar-cta .projekt-sidebar-cta--deadline")

      expect(deadline.at_css("strong").text).to include("2099")
      expect(deadline.to_html).to include(I18n.t("custom.projekt_phases.cta.deadline_html", date: deadline.at_css("strong").text))
    end

    it "says nothing about a last day where the phase has none" do
      create(:proposal_phase, projekt: projekt, active: true, start_date: 1.week.ago, end_date: nil)

      sidebar = sidebar_of(projekt)

      expect(sidebar.at_css(".projekt-sidebar-cta")).to be_present
      expect(sidebar.at_css(".projekt-sidebar-cta--deadline")).to be_nil
    end
  end

  describe "the phases" do
    it "keep the steps of a budget closed behind a button that names the step that runs" do
      budget = create(:budget, :with_heading, :accepting_now)
      budget_projekt = budget.projekt_phase.projekt
      step = budget.published_phases.first

      row = sidebar_of(budget_projekt).at_css(".sidebar-projekt-phase:has(.sidebar-projekt-budget-phases)")
      toggle = row.at_css("button.sidebar-projekt-phase-steps-toggle")

      expect(row[:class]).not_to include("-steps-open")
      expect(row["aria-expanded"]).to be_nil
      expect(toggle["aria-expanded"]).to eq "false"
      expect(row.at_css("##{toggle['aria-controls']}")[:class]).to include("sidebar-projekt-budget-phases")
      expect(toggle.at_css(".sidebar-projekt-phase-steps-toggle--now").text.strip).to eq I18n.t("custom.projekts.page.sidebar.phases.steps_now", name: step.name)
      expect(toggle.at_css(".sidebar-projekt-phase-steps-toggle--count").text.strip).to eq I18n.t("custom.projekts.page.sidebar.phases.steps_count", count: 1)
    end
  end
end

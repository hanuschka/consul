require "rails_helper"

describe "A budget whose first stage has not begun yet", type: :request do
  let(:projekt_phase) { create(:budget_phase, active: true) }
  let(:budget) { projekt_phase.reload.budget }
  let(:page) { projekt_phase.projekt.page }
  let(:html) { Capybara.string(response.body) }
  let(:first_day) { 1.month.from_now.beginning_of_day }
  let(:first_date) { I18n.l(first_day, format: :new_date_with_year) }
  let(:citizen) { create(:user, :verified) }
  let!(:investment) do
    create(:budget_investment, heading: budget.heading, title: "A bench by the pond", feasibility: "feasible",
                               valuation_finished: true, selected: true, winner: true)
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    Setting["process.budgets"] = true
    projekt_phase.settings.find_by(key: "feature.resource.users_can_create_investment_proposals")
                 &.update!(value: "active")
    budget.update!(results_enabled: true, stats_enabled: true)
    begin_with("accepting")
    InvisibleCaptcha.timestamp_enabled = false
  end

  after { InvisibleCaptcha.timestamp_enabled = true }

  # The stages from this one on, a week each from the first day; the ones before it are off.
  def begin_with(kind, first_day: self.first_day)
    kinds = Budget::Phase.kind_or_later(kind)
    budget.phases.where.not(kind: kinds).update_all(enabled: false)
    kinds.each_with_index do |later, index|
      budget.phases.where(kind: later).update_all(enabled: true, starts_at: first_day + index.weeks,
                                                  ends_at: first_day + (index + 1).weeks)
    end
  end

  def stage(kind)
    budget.phases.find_by(kind: kind)
  end

  def open_page
    get page_path(page.slug, projekt_phase_id: projekt_phase.id)
    expect(response).to have_http_status(:ok)
  end

  def create_investment
    post budget_investments_path(budget), params: {
      budget_investment: {
        resource_terms: "1",
        translations_attributes: { "0" => { locale: "en", title: "A swing", description: "For the park" }}
      }
    }
  end

  describe "the page of the project" do
    it "says in the head when the first stage begins instead of naming the last one" do
      open_page

      expect(html).to have_css(".phase-head--step", exact_text: I18n.t("custom.budgets.phase_head.starts",
                                                                       date: first_date,
                                                                       name: stage("accepting").name))
      expect(html).to have_no_css(".phase-head", text: stage("finished").name)
    end

    it "names no running stage in the side column" do
      open_page

      expect(html).to have_css(".sidebar-projekt-phase-steps-toggle--count")
      expect(html).to have_no_css(".sidebar-projekt-phase-steps-toggle--now")
      expect(html).to have_no_css(".-sub-phases .-current")
      expect(html).to have_css(".-sub-phases .-upcoming", count: budget.published_phases.count)
    end

    it "shows neither results nor winners, but the day the proposals begin" do
      open_page

      expect(html).to have_no_css("custom-tab[for='results']")
      expect(html).to have_no_content("A bench by the pond")
      expect(html).to have_css(".list-empty--text",
                               exact_text: I18n.t("custom.budgets.investments.index.informing.starts_on",
                                                  date: first_date))
      expect(html).to have_no_css(".new-resource-button")
    end

    it "names the first stage where no proposals are collected" do
      begin_with("selecting")

      open_page

      expect(html).to have_css(".list-empty--text", exact_text: I18n.t("custom.budgets.phase_head.starts",
                                                                       date: first_date,
                                                                       name: stage("selecting").name))
    end

    it "opens no results where the address asks for them" do
      get page_path(page.slug, projekt_phase_id: projekt_phase.id, section: "results")

      expect(html).to have_no_content("A bench by the pond")
    end
  end

  # Each of them works on the first day, so nothing but the date keeps it out before.
  describe "taking part" do
    before { login_as(citizen) }

    it "takes no proposal before the first day and takes one on it" do
      expect { create_investment }.not_to change { Budget::Investment.unscoped.count }

      begin_with("accepting", first_day: Time.zone.today.beginning_of_day)
      expect { create_investment }.to change { Budget::Investment.unscoped.count }.by(1)
    end

    it "takes no support before the first day and takes one on it" do
      begin_with("selecting")
      support = lambda do
        post budget_investment_votes_path(budget, investment), params: { card: "true" }, xhr: true
      end

      expect(&support).not_to change { investment.reload.total_votes }

      begin_with("selecting", first_day: Time.zone.today.beginning_of_day)
      expect(&support).to change { investment.reload.total_votes }.by(1)
    end

    it "takes no vote before the first day and takes one on it" do
      begin_with("balloting")
      vote = -> { post budget_ballot_lines_path(budget, investment_id: investment.id), xhr: true }

      expect(&vote).not_to change { Budget::Ballot::Line.count }

      begin_with("balloting", first_day: Time.zone.today.beginning_of_day)
      expect(&vote).to change { Budget::Ballot::Line.count }.by(1)
    end
  end
end

require "rails_helper"
require_relative "../shared/api_client_helper"

describe "The result of a budget proposal while its valuation is not finished", type: :request do
  include ApiClientHelper

  let(:projekt_phase) { create(:budget_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now) }
  let(:budget) { projekt_phase.reload.budget }
  let(:investment) do
    create(:budget_investment, budget: budget, heading: budget.heading, title: "A bench by the pond")
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    budget.update_column(:published, true)
  end

  def open_step(kind)
    budget.phases.where.not(kind: kind).update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
    budget.phases.where(kind: kind).update_all(enabled: true, starts_at: 1.week.ago, ends_at: 1.week.from_now)
    budget.update_column(:phase, kind)
  end

  def save_result(result, finished: false)
    investment.update_columns(feasibility: result, valuation_finished: finished,
                              valuator_explanation: "<p>What the reviewer wrote.</p>")
  end

  def status_text(key)
    I18n.t("custom.budgets.investments.statuses.card.#{key}")
  end

  def html
    expect(response).to have_http_status(:ok)
    Capybara.string(response.body)
  end

  def pills
    html.all(".resource-item--pill").map { |pill| pill.text.strip }
  end

  %w[feasible feasible_with_changes unfeasible].each do |result|
    describe "saved as #{result}" do
      it "stays under review on the page of the proposal until the valuation is finished" do
        open_step("reviewing")
        save_result(result)

        get budget_investment_path(budget, investment)

        expect(pills).to eq [status_text(:in_review)]
        expect(html).to have_no_css(".dt-detail-answer")
        expect(response.body).not_to include("What the reviewer wrote.")
      end

      it "is told on the page of the proposal once the valuation is finished" do
        open_step("reviewing")
        save_result(result, finished: true)

        get budget_investment_path(budget, investment)

        expect(pills).not_to include(status_text(:in_review))
        expect(html).to have_css(".dt-detail-answer--title")
        expect(response.body).to include("What the reviewer wrote.")
      end

      it "stays under review in the list until the valuation is finished" do
        open_step("reviewing")
        save_result(result)

        get page_path(projekt_phase.projekt.page.slug, projekt_phase_id: projekt_phase.id)
        expect(pills).to eq [status_text(:in_review)]

        investment.update_columns(valuation_finished: true)

        get page_path(projekt_phase.projekt.page.slug, projekt_phase_id: projekt_phase.id)
        expect(pills).to eq [status_text(result)]
      end

      it "stays out of the note of the old design until the valuation is finished" do
        allow(Setting).to receive(:new_design_enabled?).and_return(false)
        note = ActionController::Base.helpers.strip_tags(I18n.t("custom.budgets.investments.investment.#{result}_html"))
        open_step("reviewing")
        save_result(result)

        get budget_investment_path(budget, investment)
        expect(html).to have_css(".callout.warning",
                                 text: I18n.t("custom.budgets.investments.statuses.phases.reviewing"))
        expect(html).to have_no_css(".callout", text: note)

        investment.update_columns(valuation_finished: true)

        get budget_investment_path(budget, investment)
        expect(html).to have_css(".callout", text: note)
      end

      it "is undecided for clients of the API without admin rights until the valuation is finished" do
        open_step("reviewing")
        save_result(result)
        reader = create_api_client(name: "Reader", access_level: :public_data)
        admin = create_api_client(name: "Admin", access_level: :admin)

        data = api_investment(reader)
        expect(data).to include("feasibility" => "undecided", "undecided" => true, "feasible" => false,
                                "feasible_with_changes" => false, "unfeasible" => false)
        expect(data).not_to have_key("valuator_explanation")
        expect(api_ids(reader, result)).to be_empty
        expect(api_ids(reader, "undecided")).to eq [investment.id]

        expect(api_investment(admin)).to include("feasibility" => result, "undecided" => false)
        expect(api_ids(admin, result)).to eq [investment.id]
        expect(api_ids(admin, "undecided")).to be_empty

        investment.update_columns(valuation_finished: true)
        expect(api_investment(reader)).to include("feasibility" => result, "undecided" => false)
        expect(api_ids(reader, result)).to eq [investment.id]
        expect(api_ids(reader, "undecided")).to be_empty
      end
    end
  end

  def api_investment(client)
    get "/api/budget_investments/#{investment.id}",
        headers: { "Authorization" => "Bearer #{client.access_token}" }
    expect(response).to have_http_status(:ok)

    JSON.parse(response.body).dig("data", "budget_investment")
  end

  def api_ids(client, feasibility)
    get "/api/budgets/#{budget.id}/investments",
        params: { feasibility: feasibility },
        headers: { "Authorization" => "Bearer #{client.access_token}" }
    expect(response).to have_http_status(:ok)

    JSON.parse(response.body).dig("data", "budget_investments").map { |data| data["id"] }
  end

  describe "the filters of the public list" do
    def filtered(filter)
      budget.filter_investments(budget.investments, filter)
    end

    it "count the proposal as undecided until the valuation is finished" do
      open_step("valuating")
      save_result("unfeasible")

      expect(budget.reload.investments_filters).to include("undecided")
      expect(budget.investments_filters).not_to include("unfeasible")
      expect(filtered("undecided")).to eq [investment]
      expect(filtered("unfeasible")).to be_empty

      investment.update_columns(valuation_finished: true)

      expect(budget.reload.investments_filters).to include("unfeasible")
      expect(budget.investments_filters).not_to include("undecided")
      expect(filtered("undecided")).to be_empty
      expect(filtered("unfeasible")).to eq [investment]
    end

    it "keep a proposal that can be supported in the list of the support step" do
      open_step("selecting")
      save_result("feasible")

      supporting = Budget.find(budget.id)
      expect(supporting.default_investments_filter).to eq "feasible"
      expect(supporting.investments_filters).to include("feasible")
      expect(supporting.filter_investments(supporting.investments, "feasible")).to eq [investment]

      open_step("valuating")

      valuating = Budget.find(budget.id)
      expect(valuating.investments_filters).not_to include("feasible")
      expect(valuating.filter_investments(valuating.investments, "feasible")).to be_empty
    end

    it "narrow the map of the phase the same way" do
      open_step("valuating")
      save_result("unfeasible")

      expect(on_the_map("undecided")).to eq [investment]

      investment.update_columns(valuation_finished: true)
      other = create(:budget_investment, budget: budget, heading: budget.heading)

      expect(on_the_map("undecided")).to eq [other]
      expect(on_the_map("unfeasible")).to eq [investment]
    end

    def on_the_map(filter)
      map = MapData::BudgetPhase.new(projekt_phase: projekt_phase, filter: filter)
      map.send(:filtered_investments, Budget.find(budget.id))
    end

    it "do not offer the overview of all budgets a result that is not finished" do
      Setting["extended_feature.general.enable_investments_overview"] = "active"
      open_step("valuating")
      save_result("unfeasible")

      get investments_path(status: "unfeasible")
      expect(html).to have_no_text("A bench by the pond")

      investment.update_columns(valuation_finished: true)

      get investments_path(status: "unfeasible")
      expect(html).to have_text("A bench by the pond")
    end
  end

  it "does not call a selected proposal not selected where its valuation was never finished" do
    open_step("publishing_prices")
    save_result("feasible")
    investment.update_columns(selected: true)

    get budget_investment_path(budget, investment)

    expect(pills).not_to include(status_text(:not_selected))
    expect(pills).not_to include(status_text(:feasible))
  end

  it "keeps the saved result visible for the administration" do
    open_step("reviewing")
    save_result("unfeasible")
    login_as(create(:administrator).user)

    get adm_projekts_phase_budget_investment_path(projekt_phase, investment)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("What the reviewer wrote.")
  end
end

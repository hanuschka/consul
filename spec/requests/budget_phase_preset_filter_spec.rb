require "rails_helper"

describe "The filter a budget opens with", type: :request do
  let(:projekt_phase) { create(:budget_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now) }
  let(:budget) { projekt_phase.reload.budget }
  let(:heading) { budget.heading || create(:budget_heading, group: create(:budget_group, budget: budget)) }
  let!(:chosen) do
    create(:budget_investment, heading: heading, title: "A bench by the pond", feasibility: "feasible",
                               valuation_finished: true, selected: true)
  end
  let!(:left_out) do
    create(:budget_investment, heading: heading, title: "A fountain of gold", feasibility: "feasible",
                               valuation_finished: true, selected: false)
  end

  def open_step(kind)
    budget.phases.where.not(kind: kind).update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
    budget.phases.where(kind: kind).update_all(starts_at: 1.week.ago, ends_at: 1.week.from_now)
    budget.update_column(:phase, kind)
  end

  def filter_box
    Capybara.string(response.body).find("#sidebar_radio_filter_filter", visible: :all)
  end

  def get_phase(**params)
    get page_path(projekt_phase.projekt.page.slug, projekt_phase_id: projekt_phase.id, **params)
  end

  it "names one filter per step of the budget" do
    { "selecting" => "feasible", "valuating" => "preselected", "publishing_prices" => "selected",
      "balloting" => "selected", "reviewing_ballots" => "selected", "finished" => "winners",
      "accepting" => nil }.each do |kind, filter|
      open_step(kind)

      expect(Budget.find(budget.id).default_investments_filter).to eq filter
    end
  end

  context "while the vote runs" do
    before { open_step("balloting") }

    it "takes the filter it opens with as nothing chosen" do
      get_phase

      expect(response.body).to include("A bench by the pond")
      expect(response.body).not_to include("A fountain of gold")
      expect(filter_box).to have_css("ul[data-all-value='selected']", visible: :all)
      expect(filter_box).to have_css("li:first-child input[value='selected'][checked]", visible: :all)
      expect(filter_box).to have_css("input[value='all']:not([checked])", visible: :all)
      expect(Capybara.string(response.body)).to have_no_css(".filter-box--reset", visible: :all)
      expect(Capybara.string(response.body)).to have_css(".filter-box--groups[data-selected-count='0']",
                                                         visible: :all)
    end

    it "shows all investments once the row for all is chosen, and offers the way back" do
      get_phase(filter: "all")

      expect(response.body).to include("A bench by the pond")
      expect(response.body).to include("A fountain of gold")
      expect(filter_box).to have_css("input[value='all'][checked]", visible: :all)
      expect(Capybara.string(response.body)).to have_css(".filter-box--reset", visible: :all)
      expect(Capybara.string(response.body)).to have_css(".filter-box--groups[data-selected-count='1']",
                                                         visible: :all)
    end
  end

  it "keeps the row for all first where the step has no filter of its own to show" do
    open_step("valuating")

    get_phase

    expect(filter_box).to have_css("ul[data-all-value='all']", visible: :all)
    expect(filter_box).to have_css("li:first-child input[value='all'][checked]", visible: :all)
    expect(Capybara.string(response.body)).to have_no_css(".filter-box--reset", visible: :all)
  end
end

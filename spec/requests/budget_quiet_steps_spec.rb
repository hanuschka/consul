require "rails_helper"

describe "A budget between the steps where people take part", type: :request do
  let(:projekt_phase) { create(:budget_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now) }
  let(:budget) { projekt_phase.reload.budget }
  let(:heading) { budget.heading || create(:budget_heading, group: create(:budget_group, budget: budget)) }
  let!(:bench) do
    create(:budget_investment, heading: heading, title: "A bench by the pond", feasibility: "feasible",
                               valuation_finished: true, selected: true)
  end
  let!(:fountain) do
    create(:budget_investment, heading: heading, title: "A fountain by the gate", feasibility: "feasible",
                               valuation_finished: true, selected: true)
  end

  def open_step(kind)
    budget.phases.where.not(kind: kind).update_all(starts_at: 2.years.ago, ends_at: 1.year.ago)
    budget.phases.where(kind: kind).update_all(starts_at: 1.week.ago, ends_at: 1.week.from_now)
    budget.update_column(:phase, kind)
  end

  def start_later(kind, starts_at)
    budget.phases.where(kind: kind).update_all(starts_at: starts_at, ends_at: starts_at + 1.week)
  end

  def get_phase
    get page_path(projekt_phase.projekt.page.slug, projekt_phase_id: projekt_phase.id)
  end

  def html
    Capybara.string(response.body)
  end

  def date(time)
    I18n.l(time, format: :new_date_with_year)
  end

  describe "while it only informs" do
    it "shows the empty list of all lists, with the day the proposals begin" do
      open_step("informing")
      starts_at = 2.weeks.from_now.beginning_of_day
      start_later("accepting", starts_at)

      get_phase

      empty = html.find(".list-empty")
      expect(empty).to have_css(".list-empty--icon .fa-calendar-alt")
      expect(empty).to have_css(".list-empty--title",
                                exact_text: I18n.t("custom.empty_states.kinds.budget_informing.title"))
      expect(empty).to have_css(".list-empty--text",
                                exact_text: I18n.t("custom.budgets.investments.index.informing.starts_on",
                                                   date: date(starts_at)))
      expect(empty).to have_no_css("a")
      expect(html).to have_no_css(".new-card")
    end
  end

  describe "the status on the cards" do
    def status_pills
      html.all(".resource-item--pills .resource-item--pill")
    end

    it "shows it also where every proposal of the list stands at the same step" do
      open_step("accepting")

      get_phase

      expect(response.body).to include("A bench by the pond", "A fountain by the gate")
      feasible = I18n.t("custom.budgets.investments.statuses.card.feasible")
      expect(status_pills.map { |pill| pill.text.strip }).to eq [feasible, feasible]
    end

    it "shows it where the proposals of the list stand at different steps" do
      open_step("accepting")
      fountain.update_columns(feasibility: "unfeasible")

      get_phase

      expect(status_pills.size).to eq 2
    end

    it "keeps the star of the winners" do
      open_step("finished")
      bench.update_columns(winner: true)
      fountain.update_columns(winner: true)

      get_phase

      expect(html).to have_css(".resource-item--pill.-winner", count: 2)
    end
  end

  describe "the line in the head that says what happens" do
    def note
      html.find(".phase-head--details .phase-head--note")
    end

    it "says what the administration does and when the next step begins" do
      open_step("reviewing")
      starts_at = 3.weeks.from_now.beginning_of_day
      start_later("selecting", starts_at)

      get_phase

      next_name = Budget.find(budget.id).phases.selecting.name
      expect(note.text).to eq [
        I18n.t("custom.budgets.phase_head.note.reviewing"),
        I18n.t("custom.budgets.phase_head.next", name: next_name, date: date(starts_at))
      ].join(" ")
    end

    it "takes the summary of the phase where the budget has one" do
      budget.phases.reviewing_ballots.update!(summary: "<p>The <b>city</b> counts the votes.</p>")
      open_step("reviewing_ballots")

      get_phase

      expect(note.text).to eq "The city counts the votes."
    end

    it "stays away while people can take part" do
      %w[accepting balloting].each do |kind|
        open_step(kind)

        get_phase

        expect(html).to have_css(".phase-head--details .phase-head--step")
        expect(html).to have_no_css(".phase-head--note")
      end
    end
  end
end

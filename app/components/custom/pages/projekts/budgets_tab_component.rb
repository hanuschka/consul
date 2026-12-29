class Pages::Projekts::BudgetsTabComponent < ApplicationComponent
  delegate :can?, :projekt_feature?, :projekt_phase_feature?, to: :helpers
  attr_reader :budget, :ballot, :current_user, :heading, :investment_ids

  # head: false leaves out the budget's own heading, where the head of the phase names step and
  # money, and shows the ballot as a slim status with a sheet of the own votes.
  # investment_ids: the cards of the list a vote taken back in the sheet redraws
  def initialize(budget, ballot, current_user, head: true, investment_ids: [])
    @budget = budget
    @ballot = ballot
    @current_user = current_user
    @heading = @budget.heading
    @head = head
    @investment_ids = Array(investment_ids)
  end

  private

  def head?
    @head
  end

  def render_map?
    !budget.informing? &&
      !budget.not_started? &&
      projekt_phase_feature?(budget.projekt_phase, "form.show_map") &&
      controller_name != "offline_ballots" &&
      Setting.old_design_enabled?
  end

  def phases
    budget.published_phases
  end

  def phase_dom_id(phase)
    "phase-#{phases.index(phase) + 1}-#{phase.name.parameterize}"
  end

  def coordinates
    return unless budget.present?

    investments = if budget.publishing_prices_or_later? && budget.investments.selected.any?
      budget.investments.selected
    else
      budget.investments
    end

    MapLocation
      .with_investment_associations
      .where(mappable_id: investments.pluck(:id))
      .map(&:features_json_data)
  end
end

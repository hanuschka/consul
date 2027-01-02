load Rails.root.join("app", "models", "budget.rb")

class Budget < ApplicationRecord
  SELECTION_ANNOUNCING_PHASES = %w[publishing_prices balloting].freeze

  belongs_to :projekt_phase, optional: true
  delegate :projekt, to: :projekt_phase, allow_nil: true

  has_one :group, dependent: :destroy
  has_one :heading, through: :group
  has_many :assignment_fields, -> { order(:id) }, class_name: "Budget::AssignmentField",
                                                  inverse_of: :budget, dependent: :destroy

  accepts_nested_attributes_for :heading

  # The association above leaves saved drafts out, so they would stay behind without a place.
  before_destroy :delete_saved_drafts, prepend: true

  # The fields whose value an assigned valuator may set, the others are for reading only.
  def valuator_editable_fields
    assignment_fields.select(&:editable_by_valuators?)
  end

  def investments_filters
    [
      ("all" if selecting? || valuating? || publishing_prices? || balloting? || reviewing_ballots? || finished?),
      ("undecided" if (selecting? || valuating?) && any_investment_for?("undecided")),
      ("feasible" if (selecting? || valuating_or_later?) && any_investment_for?("feasible")),
      ("unfeasible" if (selecting? || valuating_or_later?) && any_investment_for?("unfeasible")),
      ("preselected" if valuating_or_later? && investments.preselected.any? && max_preselected.to_i > 0),
      ("not_preselected" if valuating_or_later? && investments.not_preselected.any? && max_preselected.to_i > 0),
      ("selected" if publishing_prices_or_later? && investments.selected.any?),
      ("unselected" if finished? && investments.unselected.any?),
      ("winners" if finished?)
    ].compact
  end

  # Narrows a public list by one of the filters above. A result counts only once its valuation is
  # finished. The support step is the exception: there "feasible" lists what can be supported,
  # and that does not wait for the end of the valuation.
  def filter_investments(list, filter)
    case filter
    when "undecided" then list.without_public_feasibility
    when "unfeasible" then list.with_public_feasibility("unfeasible")
    when "feasible"
      selecting? ? list.feasible : list.with_public_feasibility(Budget::Investment::FEASIBLE_VALUES)
    else list.public_send(filter)
    end
  end

  # The filter a list of investments opens with in the current phase, as long as the address
  # names none.
  def default_investments_filter
    case current_phase.kind
    when "selecting" then "feasible"
    when "valuating" then "preselected"
    when "publishing_prices", "balloting", "reviewing_ballots" then "selected"
    when "finished" then "winners"
    end
  end

  def self.send_deferred_selection_emails
    Budget::Investment.where(selection_email_deferred: true).includes(:budget).find_each do |investment|
      next unless investment.budget && investment.selection_announced?

      investment.send_selection_email
      investment.update_column(:selection_email_deferred, false) unless investment.selection_email_due?
    end
  end

  # Tells the authors of proposals that nobody selected, also when nobody touched them. Every hour for the
  # phases that began since the last run; at night for the whole last week, which catches up on missed
  # runs and leaves the staff the day where they select only after the phase has begun. While no
  # proposal is selected at all, the selection has not been made yet. An author who was already told that
  # the proposal is not preselected gets no second rejection.
  def self.send_unselected_emails(since: 7.days.ago.beginning_of_day)
    just_started = Budget::Phase.enabled.where(kind: SELECTION_ANNOUNCING_PHASES,
                                               starts_at: since..Time.zone.now)

    where(id: just_started.select(:budget_id)).find_each do |budget|
      next unless budget.non_selection_public? && budget.investments.selected.exists?

      budget.investments.valuation_finished_feasible
            .where(selected: false, email_on_selected_sent_at: nil, rejection_email_sent_at: nil)
            .find_each(&:send_selection_email)
    end
  end

  def self.selection_public_ids
    all.select(&:selection_public?).map(&:id)
  end

  def selection_open?
    return true if valuating_or_later?
    return false if price_phase_enabled?

    Budget::Phase.kind_or_later("reviewing").include?(current_phase&.kind)
  end

  def selection_public?
    return true unless price_phase_enabled?

    publishing_prices_or_later? && !price_phase.starts_at&.future?
  end

  # A proposal counts as not selected once the selection is settled: with the price phase or, without
  # one, with the voting. Until then it may still be selected, so its author hears nothing.
  def non_selection_public?
    return selection_public? if price_phase_enabled?

    voting_phase = phases.balloting
    return true unless voting_phase&.enabled?

    balloting_or_later? && !voting_phase.starts_at&.future?
  end

  def price_phase_enabled?
    price_phase&.enabled? || false
  end

  def knapsack_voting?
    voting_style == "knapsack"
  end

  def distributed_voting?
    voting_style == "distributed"
  end

  def winners_calculated?
    winners_calculated_at.present? || investments.winners.exists?
  end

  def find_or_create_stats_version
    balloting_phase_ends_at = phases.find_by(kind: "balloting").ends_at

    if balloting_phase_ends_at.present? &&
        ((Time.zone.today - balloting_phase_ends_at.to_date).to_i <= 3) &&
        stats_version &&
        stats_version.created_at.to_date != Time.zone.today.to_date
      stats_version.destroy
    end

    super
  end

  def stats_age_groups
    return [] unless projekt_phase.present?

    projekt_phase.age_ranges_for_stats.map { |ar| [ar.effective_min_age, ar.effective_max_age] }
  end

  private

    def delete_saved_drafts
      Budget::Investment.saved_drafts.where(budget_id: id).find_each(&:delete_saved_draft!)
    end

    def any_investment_for?(filter)
      filter_investments(investments, filter).any?
    end

    def price_phase
      return @price_phase if defined?(@price_phase)

      @price_phase = phases.publishing_prices
    end
end

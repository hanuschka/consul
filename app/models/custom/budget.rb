load Rails.root.join("app", "models", "budget.rb")

class Budget < ApplicationRecord
  belongs_to :projekt_phase, optional: true
  delegate :projekt, to: :projekt_phase, allow_nil: true

  has_one :group, dependent: :destroy
  has_one :heading, through: :group

  accepts_nested_attributes_for :heading

  def investments_filters
    [
      ("all" if selecting? || valuating? || publishing_prices? || balloting? || reviewing_ballots? || finished?),
      ("undecided" if (selecting? || valuating?) && investments.undecided.any?),
      ("feasible" if (selecting? || valuating_or_later?) && investments.feasible.any?),
      ("unfeasible" if (selecting? || valuating_or_later?) && investments.unfeasible.any?),
      ("preselected" if valuating_or_later? && investments.preselected.any? && max_preselected.to_i > 0),
      ("not_preselected" if valuating_or_later? && investments.not_preselected.any? && max_preselected.to_i > 0),
      ("selected" if publishing_prices_or_later? && investments.selected.any?),
      ("unselected" if finished? && investments.unselected.any?),
      ("winners" if finished?)
    ].compact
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
      next unless investment.budget&.selection_public?

      investment.send_selection_email
      investment.update_column(:selection_email_deferred, false) if investment.selection_email_deferred?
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

    def price_phase
      return @price_phase if defined?(@price_phase)

      @price_phase = phases.publishing_prices
    end
end

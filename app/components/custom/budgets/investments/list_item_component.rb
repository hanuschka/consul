# frozen_string_literal: true

class Budgets::Investments::ListItemComponent < ApplicationComponent
  include Resources::PlaceOnCard

  # The dot of a status pill. The word says it, the colour only helps.
  STATUS_COLORS = {
    submitted: "#5b6470", in_review: "#c98a04", counting: "#c98a04", feasible: "#2e7d32",
    feasible_with_changes: "#2e7d32", unfeasible: "#b3261e", not_selected: "#5b6470"
  }.freeze

  # What the phase of the budget says about an investment the review has not closed.
  PHASE_STATUS = {
    "accepting" => :submitted, "valuating" => :in_review, "reviewing" => :in_review,
    "reviewing_ballots" => :counting
  }.freeze
  UNDECIDED_STATUS = PHASE_STATUS.merge("selecting" => :in_review, "publishing_prices" => :not_selected).freeze

  attr_reader :budget_investment, :budget_investment_ids, :ballot
  delegate :management_controller?, to: :helpers
  delegate :budget, to: :budget_investment

  def initialize(budget_investment:, budget_investment_ids:, ballot:)
    @budget_investment = budget_investment
    @budget_investment_ids = budget_investment_ids
    @ballot = ballot
  end

  def component_attributes
    {
      resource: @budget_investment,
      projekt: @budget_investment.budget.projekt,
      title: budget_investment.title,
      description: budget_investment.description,
      url: budget_investment_path
    }
  end

  def sentiment
    budget_investment.sentiment
  end

  # The topics stand in the text of the card, the image stays free.
  def show_topics?
    budget_investment.labels_available? && budget_investment.projekt_labels.any?
  end

  # The crop of the map an investment with a place shows where it has no photo.
  def map_image
    card_map_image(budget_investment)
  end

  def map_marker
    card_marker_by_topics(budget_investment)
  end

  def budget_investment_path
    helpers.url_for(budget_investment)
  end

  # Where the investment stands, as a pill over the image: the result of the review while the
  # budget runs, the winners once it is finished.
  def status
    return @status if defined?(@status)

    @status = winner? ? :winner : review_status
  end

  def status_text
    t("custom.budgets.investments.statuses.card.#{status}")
  end

  def status_color
    STATUS_COLORS[status]
  end

  def winner?
    budget.finished? && budget_investment.winner?
  end

  def show_votes?
    budget_investment.should_show_votes? && location_allows_votes?
  end

  # Visitors have no ballot yet: their button leads to the sign-in.
  def show_ballot?
    budget_investment.should_show_ballots? && location_allows_ballots? &&
      (ballot.present? || helpers.current_user.blank?)
  end

  # What a card without an action still tells in its foot: the price and the votes.
  def price_fact
    budget_investment.formatted_price if budget_investment.should_show_price?
  end

  def votes_fact
    return unless budget_investment.should_show_ballots_count?

    t("custom.budgets.investments.investment.supports", count: budget_investment.total_ballot_votes)
  end

  # The supports an investment under review has gathered. There is nothing to do any more,
  # so the number needs no foot of its own: it stands in the line of the author.
  def support_count
    return unless budget_investment.feasible? && budget_investment.should_show_vote_count?

    budget_investment.total_votes
  end

  def support_count_label
    t("custom.shared.support.supports_count", count: support_count) if support_count
  end

  def location_allows_votes?
    !management_controller? &&
      controller_name != "investments" &&
      controller_name != "welcome" &&
      controller_name != "account"
  end

  def location_allows_ballots?
    !management_controller? &&
      controller_name != "investments" &&
      controller_name != "welcome" &&
      controller_name != "account"
  end

  private

    # The same cases the status note on the page of an investment tells in a sentence
    # (budgets/investments/_investment_status_callout). A finished budget names its winners
    # instead of repeating that an investment met the criteria.
    def review_status
      kind = budget.current_phase.kind

      if budget_investment.feasible_with_changes? && !budget_investment.valuation_finished?
        PHASE_STATUS[kind]
      elsif budget_investment.feasible?
        return if budget.finished?

        budget_investment.feasible_with_changes? ? :feasible_with_changes : :feasible
      elsif budget_investment.unfeasible?
        :unfeasible
      else
        UNDECIDED_STATUS[kind]
      end
    end

  # def show_status_message?
  #   (
  #     budget_investment.budget.accepting? ||
  #     budget_investment.budget.reviewing? ||
  #     budget_investment.budget.valuating? ||
  #     budget_investment.budget.publishing_prices? ||
  #     budget_investment.budget.reviewing_ballots? ||
  #     budget_investment.budget.finished?
  #   )
  # end

  # def status_message_class
  #   if budget_investment.budget.accepting?
  #     "success"
  #   else
  #     "warning"
  #   end
  # end
end

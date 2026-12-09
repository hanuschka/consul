# frozen_string_literal: true

class Budgets::Investments::ListItemComponent < ApplicationComponent
  include Resources::PlaceOnCard

  attr_reader :budget_investment, :budget_investment_ids, :ballot
  delegate :management_controller?, to: :helpers
  delegate :budget, to: :budget_investment

  def initialize(budget_investment:, budget_investment_ids:, ballot:, show_status: true)
    @budget_investment = budget_investment
    @budget_investment_ids = budget_investment_ids
    @ballot = ballot
    @show_status = show_status
  end

  # Whether the status pill tells the investments of a list apart. Where all stand at the
  # same step (all submitted, all in review) it says nothing and stays away. Winners keep
  # their star.
  def self.statuses_differ?(investments)
    statuses = investments.map do |investment|
      Resources::PillsComponent.new(resource: investment).budget_status_key
    end

    statuses.include?(:winner) || statuses.uniq.size > 1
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

  # Where the review stands and the sentiment, as pills over the image; the detail page
  # shows the same ones.
  def pills
    @pills ||= Resources::PillsComponent.new(resource: budget_investment, status: @show_status)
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

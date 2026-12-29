# frozen_string_literal: true

# The table of the investments of a budget. Which columns it shows follows the phase, as the
# tile does: Vorschlag, Stand der Prüfung (where an investment has one), Thema, Kosten, Stimmen
# (while and after balloting), Unterstützungen (while and after supporting) and the button
# of the tile, the support or the ballot. On a phone the votes or the supports stand right
# of the title.
class Budgets::Investments::TableComponent < Resources::List::TableComponent
  def initialize(investments:, investment_ids: nil, ballot: nil, show_status: true, **options)
    super(resources: investments, **options)
    @investment_ids = investment_ids || investments.map(&:id)
    @ballot = ballot
    @show_status = show_status
  end

  def columns
    @columns ||= [
      column(:title, t("custom.list_views.columns.proposal")),
      (column(:review, phone: :meta) if show_status?),
      (column(:topic, phone: :meta) if any_topics?),
      (column(:costs, numeric: true, phone: costs_on_phone) if any_price?),
      (column(:votes, numeric: true, order: offered("ballots"), phone: :value) if any_votes?),
      (supports_column if any_supports?),
      (column(:action) if any_action?)
    ].compact
  end

  def default_caption
    t("custom.list_views.captions.investments")
  end

  def title(investment)
    investment.title
  end

  def url(investment)
    helpers.url_for(investment)
  end

  # Where the review stands, the winner in green.
  def cell_review(investment)
    pill = Resources::PillsComponent.new(resource: investment).pills.find { |item| item.kind == :status }
    return if pill.nil?

    text = pill.text.presence || t(pill.key, **(pill.options || {}))
    status(text, pill.winner ? :green : (pill.color.presence || :grey))
  end

  def cell_topic(investment)
    topics(investment)
  end

  def cell_costs(investment)
    quiet(investment.formatted_price) if investment.should_show_price?
  end

  def cell_votes(investment)
    helpers.number_with_delimiter(investment.total_ballot_votes) if investment.should_show_ballots_count?
  end

  def live_columns
    [:supports]
  end

  def cell_supports(investment)
    helpers.number_with_delimiter(investment.total_votes) if supports?(investment)
  end

  # The button of the tile, made small; the answer of the server finds it by its id.
  def cell_action(investment)
    if votes_button?(investment)
      tag.div(id: "#{dom_id(investment)}_votes", class: "supports-container") do
        render Budgets::Investments::VotesComponent.new(investment, investment_ids: @investment_ids,
                                                                    card: true)
      end
    elsif ballot_button?(investment)
      tag.div(id: "#{dom_id(investment)}_ballot", class: "supports-container js-support-holder") do
        render "/budgets/investments/ballot", investment: investment, investment_ids: @investment_ids,
                                              ballot: @ballot, card: true
      end
    end
  end

  private

    # The review column stands wherever an investment has a status, also where all share it.
    def show_status?
      @show_status && resources.any? do |investment|
        Resources::PillsComponent.new(resource: investment).budget_status_key.present?
      end
    end

    # The supports stand right of the title on a phone where no votes stand there.
    def supports_column
      column(:supports, numeric: true, order: offered("supports", "total_votes"),
                        phone: (:value unless any_votes?))
    end

    def costs_on_phone
      any_votes? || any_supports? ? :meta : :value
    end

    # The first of the orders the list offers, nil for none.
    def offered(*orders)
      orders.find { |order| @orders.include?(order) }
    end

    def any_topics?
      resources.any? { |investment| investment.labels_available? && investment.projekt_labels.any? }
    end

    def any_price?
      resources.any?(&:should_show_price?)
    end

    def any_votes?
      resources.any?(&:should_show_ballots_count?)
    end

    def any_supports?
      resources.any? { |investment| supports?(investment) }
    end

    def any_action?
      resources.any? { |investment| votes_button?(investment) || ballot_button?(investment) }
    end

    def supports?(investment)
      investment.feasible? && investment.should_show_vote_count?
    end

    # The same conditions as the tile (Budgets::Investments::ListItemComponent).
    def votes_button?(investment)
      investment.feasible? && investment.should_show_votes? && in_a_phase?
    end

    def ballot_button?(investment)
      investment.feasible? && !investment.should_show_votes? && investment.should_show_ballots? &&
        in_a_phase? && (@ballot.present? || helpers.current_user.blank?)
    end

    def in_a_phase?
      !helpers.management_controller? && %w[investments welcome account].exclude?(helpers.controller_name)
    end
end

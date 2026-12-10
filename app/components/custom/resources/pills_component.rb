# frozen_string_literal: true

# The pills of an entry: what its card shows over the image and the sheet of its detail page
# over the photo. This is the one place that knows which pills a module shows, so a card and
# the page it leads to always agree.
#
#   proposal          the sentiment
#   budget investment where the review stands (or that it won), and the sentiment
#   deficiency report its status
#   idea              how long it still runs, otherwise its status
#   offer             that it is paused, switched off or expired, otherwise when it was updated
#   municipal plan    when it was updated
class Resources::PillsComponent < ApplicationComponent
  # text or a key to translate; color: the dot (or the symbol); icon: a symbol instead of the dot
  Pill = Struct.new(:kind, :text, :key, :options, :color, :icon, :symbol_color, :dot, :winner,
                    keyword_init: true)

  # The dot of the status of an investment. The word says it, the colour only helps.
  BUDGET_STATUS_COLORS = {
    submitted: "#5b6470", in_review: "#c98a04", counting: "#c98a04", feasible: "#2e7d32",
    feasible_with_changes: "#2e7d32", unfeasible: "#b3261e", not_selected: "#5b6470"
  }.freeze

  # What the phase of the budget says about an investment the review has not closed.
  BUDGET_PHASE_STATUS = {
    "accepting" => :submitted, "valuating" => :in_review, "reviewing" => :in_review,
    "reviewing_ballots" => :counting
  }.freeze
  BUDGET_UNDECIDED_STATUS = BUDGET_PHASE_STATUS.merge("selecting" => :in_review,
                                                      "publishing_prices" => :not_selected).freeze

  # What an offer that is not public says instead of its date, and the symbol it wears.
  OFFER_STATE_ICONS = { suspended: "eye-slash", deactivated: "power-off",
                        expired: "calendar-times" }.freeze

  attr_reader :resource

  # status: false leaves the status of a budget investment away (a list where all stand at
  # the same step); the sentiment stays.
  def initialize(resource:, status: true)
    @resource = resource
    @status = status
  end

  def render?
    any?
  end

  # Asked before a card fills its header: it reads the entry only, no texts.
  def any?
    pills.any?
  end

  def pills
    @pills ||= case resource
               when Budget::Investment then [budget_status_pill, sentiment_pill]
               when DeficiencyReport then [report_status_pill]
               when Idea then [idea_pill]
               when Offer then offer_pills
               when MunicipalPlan
                 [updated_pill("custom.municipal_plans.index.updated_on", resource.display_updated_on)]
               else [sentiment_pill]
               end.compact
  end

  # Where the review of a budget investment stands (:winner, :feasible, ...), nil for none.
  # A list asks it of all its entries to see whether the pill tells them apart.
  def budget_status_key
    budget_status if resource.is_a?(Budget::Investment)
  end

  def text(pill)
    pill.text.presence || t(pill.key, **(pill.options || {}))
  end

  def classes(pill)
    return "resource-item--sentiment-pill" if pill.kind == :sentiment

    ["resource-item--pill", ("-dot" if pill.dot), ("-winner" if pill.winner)]
  end

  def style(pill)
    styles = []
    styles << "--dt-sentiment: #{pill.color}" if pill.color.present?
    styles << "--dt-pill-symbol: #{pill.symbol_color}" if pill.symbol_color.present?
    styles.join("; ").presence
  end

  private

    def sentiment_pill
      sentiment = resource.try(:sentiment)
      return if sentiment.blank?

      Pill.new(kind: :sentiment, text: sentiment.name, color: sentiment.color)
    end

    def budget_status_pill
      return unless @status

      status = budget_status
      return if status.blank?

      if status == :winner
        Pill.new(kind: :status, key: "custom.budgets.investments.statuses.card.winner",
                 icon: "fas fa-star", symbol_color: "var(--dt-brand, #004a83)", winner: true)
      else
        Pill.new(kind: :status, key: "custom.budgets.investments.statuses.card.#{status}",
                 color: BUDGET_STATUS_COLORS[status], dot: true)
      end
    end

    # The result of the review while the budget runs, the winners once it is finished. The
    # same cases the note on the page of an investment tells in a sentence.
    def budget_status
      budget = resource.budget
      return :winner if budget.finished? && resource.winner?

      kind = budget.current_phase.kind

      if resource.feasible_with_changes? && !resource.valuation_finished?
        BUDGET_PHASE_STATUS[kind]
      elsif resource.feasible?
        return if budget.finished?

        resource.feasible_with_changes? ? :feasible_with_changes : :feasible
      elsif resource.unfeasible?
        :unfeasible
      else
        BUDGET_UNDECIDED_STATUS[kind]
      end
    end

    def report_status_pill
      status = resource.status
      return if status.blank?

      Pill.new(kind: :status, text: status.title, color: status.color.presence,
               symbol_color: status.color.presence, icon: ("fas fa-#{status.icon}" if status.icon.present?),
               dot: status.icon.blank?)
    end

    def offer_pills
      states = OFFER_STATE_ICONS.select { |state, _| resource.public_send(:"#{state}?") }
      return [updated_pill("custom.offers.index.updated_on", resource.updated_at&.to_date)] if states.empty?

      states.map do |state, icon|
        Pill.new(kind: :status, key: "custom.offers.index.#{state}_label", icon: "fas fa-#{icon}")
      end
    end

    # When the entry was last updated; nothing for one that is not saved yet.
    def updated_pill(key, date)
      return if date.blank?

      Pill.new(kind: :status, key: key, options: { date: l(date, format: "%d.%m.%Y") })
    end

    # A running idea says how long it still runs, any other its status.
    def idea_pill
      if resource.status == "active" && resource.remaining_days.to_i.positive?
        Pill.new(kind: :status, key: "custom.shared.dates.days_left",
                 options: { count: resource.remaining_days }, icon: "far fa-clock")
      else
        Pill.new(kind: :status, key: "ideas.status.#{resource.status}")
      end
    end
end

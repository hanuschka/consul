# The state of a ballot while the vote runs (form decided 05.12.2026): large what is left, a
# track on which every choice is a piece of its own, as wide as its price, and beside it what is
# given, in the words of the way the budget is voted on. On a small screen it carries the way
# to the own votes (Budgets::Ballot::MineComponent in a sheet). What moves when a vote is given
# or taken back is the work of custom/ballot_status.js.
# Decision and texts: product-management/consul/design/galerie/buergerhaushalt.
class Budgets::Ballot::StatusComponent < ApplicationComponent
  SHEET_ID = "ballot_sheet".freeze
  # With more votes a place for each would get too narrow: then the track is one line.
  MOST_SLOTS = 25

  attr_reader :ballot, :heading

  def initialize(ballot, heading)
    @ballot = ballot
    @heading = heading
  end

  private

    def budget
      ballot.budget
    end

    # A budget is either spent as money or handed out as votes.
    def money?
      budget.voting_style == "knapsack"
    end

    def available
      @available ||= [ballot.amount_available(heading).to_i, 0].max
    end

    def spent
      @spent ||= ballot.amount_spent(heading).to_i
    end

    def limit
      @limit ||= ballot.amount_limit(heading).to_i
    end

    def complete?
      !available.positive?
    end

    # Money is left, but none of the proposals that can still be chosen fits into it.
    def full?
      return @full if defined?(@full)

      @full = money? && spent.positive? && available.positive? &&
              Budget::Investment.where(heading_id: heading.id).selected
                                .where.not(id: ballot.investment_ids)
                                .where(price: ..available).none?
    end

    # Nothing more can be chosen: the ballot is done, though it can still be changed.
    def done?
      complete? || full?
    end

    def free
      if money?
        words("free.money", amount: budget.formatted_amount(available))
      else
        words("free.votes", count: available)
      end
    end

    # The figure of what is left, drawn large.
    def amount
      money? ? budget.formatted_number(available) : available.to_s
    end

    # The words that follow the figure. A language that does not start with it shows the whole.
    def unit
      free.start_with?(amount) ? free.delete_prefix(amount).strip : nil
    end

    # What is left as it is drawn: the figure large and its words beside it, or, once nothing is
    # left, a check and the words for it.
    def free_parts
      if complete?
        tag.span(class: "ballot-status--done") { safe_join([check, tag.span(words("complete.short"))]) }
      elsif unit.present?
        safe_join([tag.span(amount, class: "ballot-status--amount"), tag.span(unit, class: "ballot-status--unit")], " ")
      else
        tag.span(free, class: "ballot-status--unit")
      end
    end

    # Drawn by its line once the ballot is done (custom/ballot_status.js).
    def check
      tag.svg(class: "ballot-status--check", width: 24, height: 24, viewBox: "0 0 24 24",
              "aria-hidden": true, focusable: false) do
        safe_join([tag.circle(cx: 12, cy: 12, r: 12),
                   tag.path(d: "M6.8 12.6l3.5 3.5 7-7.5", pathLength: 1)])
      end
    end

    def complete_text
      words("complete.#{money? ? "money" : "votes"}")
    end

    def spent_text
      if money?
        words("spent.money", spent: budget.formatted_number(spent), limit: budget.formatted_amount(limit))
      else
        words("spent.votes", spent: spent, count: limit)
      end
    end

    def state
      if spent.zero? && !complete?
        words("start")
      elsif complete?
        words("saved")
      elsif full?
        words("full")
      else
        spent_text
      end
    end

    # What the track says to whoever cannot see it.
    def value_text
      complete? ? complete_text : "#{spent_text}, #{free}"
    end

    # What a screen reader hears after a vote, behind the name of the proposal.
    def live_text
      if complete?
        "#{complete_text}. #{words("saved")}"
      elsif full?
        "#{free}. #{words("live.full")} #{words("saved")}"
      else
        "#{free}."
      end
    end

    def percentage
      return 0 unless limit.positive?

      (100.0 * spent / limit).round.clamp(0, 100)
    end

    def lines
      @lines ||= ballot.lines.where(heading_id: heading.id).includes(:investment).order(:id)
                       .select(&:investment)
    end

    # A choice is worth its price where money is spent, and its votes everywhere else.
    def worth(line)
      if money?
        line.investment.price.to_i
      elsif budget.distributed_voting?
        [line.line_weight.to_i, 1].max
      else
        1
      end
    end

    # A place for every vote, as long as they stay wide enough to be told apart.
    def slots?
      !money? && limit <= MOST_SLOTS
    end

    # A figure of a million and more needs a smaller type on a small screen.
    def long?
      money? && limit >= 1_000_000
    end

    def chosen
      @chosen ||= ballot.lines.where(heading_id: heading.id).count
    end

    # What the script needs to count in the figures of the language and to say what a vote
    # would leave, before it is given.
    def script_data
      data = { style: money? ? "money" : "votes",
               delimiter: budget.formatted_number(1000).delete("0-9"),
               preview_complete: words("preview.complete") }

      if money?
        data.merge(preview: words("preview.money", amount: budget.formatted_amount(0).sub("0", "%{n}")))
      else
        data.merge(preview_one: words("preview.votes", count: 1),
                   preview_other: words("preview.votes", count: "%{n}"))
      end
    end

    def figures_data
      { left: available, spent: spent, limit: limit, done: done?.to_s, live: live_text }
    end

    def words(key, **options)
      t("custom.budgets.ballot_status.#{key}", **options)
    end
end

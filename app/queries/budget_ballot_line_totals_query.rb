class BudgetBallotLineTotalsQuery < ApplicationQuery
  PHYSICAL_BALLOT_SQL = "COALESCE(budget_ballots.physical, false)".freeze
  EMPTY_ROW = [0, 0, nil].freeze

  Totals = Struct.new(
    :lines_count, :weight_online, :weight_offline, :last_line_created_at,
    keyword_init: true
  ) do
    def weight_total
      weight_online + weight_offline
    end
  end

  def initialize(budget_id)
    @budget_id = budget_id
  end

  def call
    rows_by_physical = grouped_rows
    online_count, online_weight, online_last_created_at = rows_by_physical.fetch(false, EMPTY_ROW)
    offline_count, offline_weight, offline_last_created_at = rows_by_physical.fetch(true, EMPTY_ROW)

    Totals.new(
      lines_count: online_count + offline_count,
      weight_online: online_weight.to_i,
      weight_offline: offline_weight.to_i,
      last_line_created_at: [online_last_created_at, offline_last_created_at].compact.max
    )
  end

  private

    def grouped_rows
      Budget::Ballot::Line
        .joins(:ballot)
        .where(budget_id: @budget_id, budget_ballots: { conditional: false })
        .group(Arel.sql(PHYSICAL_BALLOT_SQL))
        .pluck(
          Arel.sql(PHYSICAL_BALLOT_SQL),
          Arel.sql("COUNT(*)"),
          Arel.sql("SUM(budget_ballot_lines.line_weight)"),
          Arel.sql("MAX(budget_ballot_lines.created_at)")
        )
        .to_h { |physical, *totals| [physical, totals] }
    end
end

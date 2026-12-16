# The results of a matrix question as one table (CON-3628): a row per row of the question,
# a column per answer in the order of the answers, in every cell the share the bars of
# that row show (Polls::ResultFigures), the strongest of a row in bold. Where "Details"
# is offered, a cell with votes opens the window "Details" for that answer.
#
# question is the hash of the matrix question that ProjektEvaluations::AggregateStatistics builds.
# Rows whose answers differ in title or order give no table: the bars alone remain.
class Polls::ResultMatrixComponent < ApplicationComponent
  attr_reader :question, :respondents, :poll_id, :details

  def initialize(question:, respondents:, poll_id:, details: false)
    @question = question
    @respondents = respondents
    @poll_id = poll_id
    @details = details
  end

  def render?
    rows.any? && columns.size >= 2 && rows.all? { |row| answer_titles(row) == columns }
  end

  def rows
    question["nested_questions"] || []
  end

  def columns
    @columns ||= answer_titles(rows.first || {})
  end

  def caption
    t("custom.polls.detail.figures.matrix.caption", title: question["title"])
  end

  def people(row)
    figures(row).people
  end

  def cell(row, title)
    figures(row).rows.find { |entry| entry.title == title }
  end

  # The background of a cell deepens with its share, at most to 40 % of the brand colour.
  def tint(entry)
    "--tint: #{(entry.share * 0.4).round(1)}%"
  end

  def cell_class(entry)
    ["dt-result-matrix--cell", ("-lead" if entry.lead)].compact.join(" ")
  end

  def figure(entry)
    safe_join([tag.strong(number_to_percentage(entry.share, precision: 0)),
               tag.span(" · #{votes_text(entry)}", class: "show-for-sr")])
  end

  def details_for?(entry)
    details && entry.id.present? && entry.count.positive?
  end

  def details_data(row, entry)
    { url: details_poll_question_answer_path(poll_id, entry.id, row_id: row["row_id"]),
      title: "#{row["title"]}: #{entry.title} · #{votes_text(entry)}" }
  end

  def details_label(row, entry)
    t("custom.polls.detail.figures.matrix.details_for",
      row: row["title"], answer: entry.title, share: number_to_percentage(entry.share, precision: 0))
  end

  private

    def votes_text(entry)
      t("custom.polls.detail.figures.votes", count: entry.count)
    end

    def answer_titles(row)
      (row["answers"] || []).map { |answer| answer["title"] }
    end

    def figures(row)
      @figures ||= {}
      @figures[row["id"]] ||= Polls::ResultFigures.new(row, respondents: respondents[row["id"]])
    end
end

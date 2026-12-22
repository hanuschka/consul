# The figures of one question the way the results page of a poll shows them (round 14,
# galerie/abstimmungen/ENTSCHEIDUNGEN.md): one row per answer for every kind of question,
# whole percentages that never exceed 100, and for a question with points the points and
# their share of all points.
#
# It reads the hash ProjektEvaluations::AggregateStatistics builds per question. The
# percentage in that hash is the share of all voters of the poll, which gives "200.0%"
# where an answer can take several points; here the share is counted anew.
class Polls::ResultFigures
  Row = Struct.new(:id, :title, :count, :share, :lead, :open_texts, keyword_init: true)

  attr_reader :vote_type, :respondents, :average

  # respondents: how many people answered the question online.
  def initialize(question, respondents: 0)
    @vote_type = question["vote_type"].to_s
    @answers = question["answers"] || []
    @average = question["average"]
    @respondents = respondents.to_i
  end

  def points?
    vote_type == "multiple_with_weight"
  end

  def multiple?
    vote_type == "multiple"
  end

  def scale?
    vote_type == "rating_scale"
  end

  # Every answer of the question takes free text: there is nothing to compare.
  def open_only?
    @answers.any? && @answers.all? { |answer| answer.key?("open_texts") }
  end

  # Votes, or points where the question hands out points.
  def total
    @total ||= @answers.sum { |answer| answer["count"].to_i }
  end

  # People who answered. Where one person gives one answer that is the sum of the
  # votes, which also holds the votes counted at a polling station. Where several
  # answers are allowed it is the number of people who answered online, and never less
  # than the votes of the strongest answer.
  def people
    @people ||= if points?
                  respondents
                elsif multiple?
                  [respondents, top].max
                else
                  total
                end
  end

  # In the order of the votes, the strongest first; a scale keeps its own order.
  def rows
    @rows ||= begin
      list = @answers.map do |answer|
        count = answer["count"].to_i

        Row.new(
          id: answer["id"],
          title: answer["title"],
          count: count,
          share: share_of(count),
          lead: lead?(count),
          open_texts: answer["open_texts"]
        )
      end

      scale? ? list : list.each_with_index.sort_by { |row, index| [-row.count, index] }.map(&:first)
    end
  end

  private

    def top
      @top ||= @answers.map { |answer| answer["count"].to_i }.max.to_i
    end

    # The strongest answer stands out, several where they share the lead; where every
    # answer has the same votes none does.
    def lead?(count)
      top.positive? && count == top && !level?
    end

    def level?
      @answers.size > 1 && @answers.all? { |answer| answer["count"].to_i == top }
    end

    # Points: the share of all points. Several answers: the share of the people who
    # chose this one. Otherwise the share of all votes.
    def share_of(count)
      base = multiple? ? people : total
      return 0 if base.zero?

      [(count * 100.0 / base).round, 100].min
    end
end

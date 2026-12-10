# The figures of one question on the results tab, a port of the arithmetic in
# the platform's web/src/components/results/QuestionResultCard.tsx. Works on
# an entry of results["questions"] (string keys).
#
# Percentages are per answer for single choice and rating, per participant for
# multiple choice (the platform counts distinct responses in `answered`).
class Mitmachbox::QuestionResult
  TYPE_KEYS = { "single_choice" => :single, "multiple_choice" => :multiple, "rating" => :rating }.freeze

  def initialize(question, responses_total:)
    @question = question
    @responses_total = responses_total
  end

  # Runs that could have answered: branching routes runs past a question, and
  # those never saw it. Never more than the (possibly filtered) total.
  def base
    [@question["reached"], @responses_total].min
  end

  # Runs that did not reach the question.
  def skipped
    [@responses_total - @question["reached"], 0].max
  end

  def percent(option)
    return 0 if answered.zero?

    (option["count"] * 100.0 / answered).round
  end

  # Rating only: average on the scale, weighted by the option's position.
  def average
    return nil unless type_key == :rating && answered.positive?

    @question["options"].sum { |option| option["count"] * option["position"] } / answered.to_f
  end

  # A type this client does not know (the platform got a new one) is read
  # like single choice, so one new type does not take the whole tab down.
  def type_key
    TYPE_KEYS.fetch(@question["question_type"], :single)
  end

  # False for a type this client does not know: the card then shows no type
  # badge rather than a wrong one.
  def known_type?
    TYPE_KEYS.key?(@question["question_type"])
  end

  def open_option?
    @question["options"].any? { |option| option["open_answer"] }
  end

  private

  def answered
    @question["answered"]
  end
end

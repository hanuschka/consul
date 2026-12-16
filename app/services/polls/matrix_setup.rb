class Polls::MatrixSetup
  include ActiveModel::Model
  include ActiveModel::Attributes

  FIELD_OF_ERROR = {
    rows_blank: :rows,
    rows_duplicate: :rows,
    rows_too_short: :rows,
    answers_too_few: :answers,
    answers_duplicate: :answers,
    vote_type: :vote_type,
    max_votes: :max_votes,
    locked: :base,
    invalid: :base
  }.freeze

  attribute :rows, :string
  attribute :answers, :string
  attribute :vote_type, :string, default: "unique"
  attribute :max_votes, :integer, default: 2
  attribute :mandatory, :boolean, default: false

  def self.model_name
    ActiveModel::Name.new(self, nil, "MatrixSetup")
  end

  def self.from(question)
    max_votes = question.votation_type&.max_votes.to_i

    new(
      rows: question.rows.map(&:title).join("\n"),
      answers: question.question_answers.sort_by(&:given_order).map(&:title).join("\n"),
      vote_type: max_votes > 1 ? "multiple" : "unique",
      max_votes: max_votes > 1 ? max_votes : 2,
      mandatory: question.answer_mandatory?
    )
  end

  def apply(question)
    builder = Polls::MatrixBuilder.new(question, rows: rows, answers: answers, vote_type: vote_type,
                                                 max_votes: max_votes, mandatory: mandatory)
    return true if builder.call

    builder.errors.each do |key|
      errors.add(FIELD_OF_ERROR.fetch(key, :base),
                 I18n.t("adm.projekts.poll_questions.matrix.errors.#{key}",
                        minimum: Polls::MatrixBuilder::ROW_TITLE_MINIMUM))
    end
    false
  end
end

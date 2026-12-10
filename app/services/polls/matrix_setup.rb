# The form behind a matrix question in the administration (CON-3628): rows and answers
# as one text each, one per line, the kind of choice, the maximum per row and whether
# every row must be answered. Hands them to Polls::MatrixBuilder and puts what stopped
# the builder on the field it belongs to.
class Polls::MatrixSetup
  include ActiveModel::Model
  include ActiveModel::Attributes

  FIELD_OF_ERROR = {
    rows_blank: :rows,
    rows_duplicate: :rows,
    rows_too_short: :rows,
    rows_in_use: :rows,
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

  def self.from(bundle)
    rows = bundle.nested_questions.to_a
    first = rows.first

    new(
      rows: rows.map(&:title).join("\n"),
      answers: bundle.matrix_columns.join("\n"),
      vote_type: first&.vote_type.presence_in(Poll::Question::MATRIX_VOTE_TYPES) || "unique",
      max_votes: first&.votation_type&.max_votes.presence || 2,
      mandatory: rows.any? && rows.all?(&:answer_mandatory?)
    )
  end

  def apply(bundle)
    @builder = Polls::MatrixBuilder.new(bundle, rows: rows, answers: answers, vote_type: vote_type,
                                                max_votes: max_votes, mandatory: mandatory)
    builder = @builder
    return true if builder.call

    builder.errors.each do |key|
      errors.add(FIELD_OF_ERROR.fetch(key, :base),
                 I18n.t("adm.projekts.poll_questions.matrix.errors.#{key}",
                        minimum: Polls::MatrixBuilder::ROW_TITLE_MINIMUM))
    end
    false
  end

  # The questions contextualized by one of the rows, to rebuild their clones after a save.
  def contextualized_dependents
    @builder ? @builder.contextualized_dependents.to_a : []
  end
end

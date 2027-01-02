# What a project manager changes on one statement. The passage is chosen by its
# first and last sentence, so it always stays the citizen's own words.
class EvaluationStatements::Correction
  include ActiveModel::Model
  include ActiveModel::Attributes

  ATTRIBUTES = %i[theme_id kind label first_sentence last_sentence].freeze

  attribute :theme_id, :integer
  attribute :kind, :string
  attribute :label, :string
  attribute :first_sentence, :integer
  attribute :last_sentence, :integer

  validates :kind, inclusion: { in: EvaluationStatement.kinds.keys }
  validates :label, presence: true, length: { maximum: EvaluationStatement::LABEL_MAX }
  validate :known_theme, :passage_in_order

  # themes: those of the phase. Anything else counts as no theme.
  def initialize(statement, text, themes, attributes = {})
    @statement = statement
    @text = text
    @themes = themes
    super(current.merge(attributes))
    self.label = label.to_s.squish
  end

  def segments
    @segments ||= EvaluationStatements::Segmenter.call(@text)
  end

  def save
    return false unless valid?

    @statement.assign_attributes(kind: kind, label: label, evaluation_theme_id: theme_id, **passage)
    @statement.assigned_at = Time.current if @statement.evaluation_theme_id_changed?
    @statement.edited_at = Time.current if @statement.changed?
    @statement.save!
  end

  private

    def current
      @current ||= {
        theme_id: @themes.map(&:id).find { it == @statement.evaluation_theme_id },
        kind: @statement.kind,
        label: @statement.label,
        first_sentence: segments.find { it.end_pos > @statement.start_pos }&.number,
        last_sentence: segments.reverse.find { it.start_pos < @statement.end_pos }&.number
      }
    end

    # Only what was really chosen, so saving a new label never moves a passage.
    def passage
      return {} if [first_sentence, last_sentence] == current.values_at(:first_sentence, :last_sentence)

      { start_pos: sentence(first_sentence).start_pos, end_pos: sentence(last_sentence).end_pos }
    end

    def sentence(number)
      segments.find { it.number == number }
    end

    def known_theme
      errors.add(:theme_id, :inclusion) unless theme_id.nil? || @themes.map(&:id).include?(theme_id)
    end

    def passage_in_order
      errors.add(:first_sentence, :inclusion) unless sentence(first_sentence)
      errors.add(:last_sentence, :inclusion) unless sentence(last_sentence)
      return if errors.include?(:first_sentence) || errors.include?(:last_sentence)

      errors.add(:last_sentence, :before_first) if last_sentence < first_sentence
    end
end

# A theme that groups the statements of a phase, or of one question or form
# field. A statement whose theme is deleted stays and is unassigned again.
class EvaluationTheme < ApplicationRecord
  TITLE_MAX = 120

  belongs_to :projekt_phase
  belongs_to :poll_question, class_name: "Poll::Question", optional: true
  belongs_to :formular_field, optional: true
  belongs_to :approved_by, class_name: "User", optional: true
  belongs_to :response_author, class_name: "User", optional: true
  has_many :evaluation_statements, dependent: :nullify

  enum :origin, { ai: "ai", manual: "manual" }, prefix: true

  scope :approved, -> { where.not(approved_at: nil) }
  scope :corrected, -> { where.not(edited_at: nil).or(origin_manual) }
  scope :answered, -> { where.not(response: [nil, ""]) }
  # What the AI may still rewrite: nobody has edited or approved it.
  scope :untouched, -> { origin_ai.where(edited_at: nil, approved_at: nil) }

  normalizes :title, with: -> { it.squish }
  normalizes :summary, :response, with: -> { it.gsub("\r\n", "\n").strip.presence }

  validates :title, presence: true, length: { maximum: TITLE_MAX }

  before_save :unpublish_empty_response

  def approved?
    approved_at.present?
  end

  def approve!(user)
    update!(approved_at: Time.current, approved_by: user)
  end

  def withdraw_approval!
    update!(approved_at: nil, approved_by: nil)
  end

  # Visitors see the answer from now on, as long as they see the theme.
  def publish_response!
    return false if response.blank?

    update!(response_published_at: Time.current)
  end

  def withdraw_response!
    update!(response_published_at: nil)
  end

  def response_published?
    response.present? && response_published_at.present?
  end

  # Nothing that somebody wrote is lost: both texts go into the other theme,
  # which has to be approved again, as its answer has to be published again.
  def merge_into!(other)
    transaction do
      evaluation_statements.update_all(evaluation_theme_id: other.id, updated_at: Time.current)
      other.update!(
        summary: [other.summary, summary].compact_blank.join("\n\n"),
        response: [other.response, response].compact_blank.join("\n\n"),
        response_author: other.response_author || response_author, response_published_at: nil,
        edited_at: Time.current, approved_at: nil, approved_by: nil
      )
      destroy!
    end
  end

  private

    # Or the next answer would be public before anybody decided so.
    def unpublish_empty_response
      self.response_published_at = nil if response.blank?
    end
end

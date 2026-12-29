# A theme that groups the statements of a phase, or of one question or form
# field. A statement whose theme is deleted stays and is unassigned again.
class EvaluationTheme < ApplicationRecord
  belongs_to :projekt_phase
  belongs_to :poll_question, class_name: "Poll::Question", optional: true
  belongs_to :formular_field, optional: true
  belongs_to :approved_by, class_name: "User", optional: true
  belongs_to :response_author, class_name: "User", optional: true
  has_many :evaluation_statements, dependent: :nullify

  enum :origin, { ai: "ai", manual: "manual" }, prefix: true

  validates :title, presence: true
end

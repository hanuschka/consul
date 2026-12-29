# One text of a participation phase that is evaluated for statements: which
# contribution it belongs to and whether it has been read. The text itself is
# never stored here, only its digest -- the wording always comes from the
# contribution, so an edited or deleted one leaves no copy behind.
class EvaluationSource < ApplicationRecord
  belongs_to :projekt_phase
  belongs_to :source, polymorphic: true
  belongs_to :poll_question, class_name: "Poll::Question", optional: true
  has_many :evaluation_statements, dependent: :destroy

  enum :status, {
    pending: "pending",
    done: "done",
    failed: "failed"
  }

  validates :source_id, uniqueness: { scope: [:source_type, :field_key] }
end

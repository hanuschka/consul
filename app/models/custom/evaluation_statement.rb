# One thing a citizen says in a contribution. start_pos and end_pos (exclusive)
# point into the contribution's text as EvaluationStatements::ContributionText
# cleans it; label is a short version in the model's own words.
class EvaluationStatement < ApplicationRecord
  LABEL_MAX = 80

  belongs_to :evaluation_source
  belongs_to :evaluation_theme, optional: true

  enum :kind, {
    problem: "problem",
    solution: "solution",
    concern: "concern",
    information: "information"
  }, prefix: true

  enum :origin, { ai: "ai", manual: "manual" }, prefix: true

  scope :kept, -> { where(dismissed_at: nil) }
  scope :dismissed, -> { where.not(dismissed_at: nil) }
  # Nobody has looked for a theme yet. Without a theme but with assigned_at the
  # statement was left out on purpose and is not sent to the AI again.
  scope :ungrouped, -> { kept.where(evaluation_theme_id: nil, assigned_at: nil) }
  scope :corrected, -> { where.not(edited_at: nil).or(dismissed) }

  validates :kind, presence: true
  validates :label, presence: true, length: { maximum: LABEL_MAX }
  validates :start_pos, numericality: { greater_than_or_equal_to: 0 }
  validates :end_pos, comparison: { greater_than: :start_pos }
end

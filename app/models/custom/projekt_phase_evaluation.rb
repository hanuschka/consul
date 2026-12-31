class ProjektPhaseEvaluation < ApplicationRecord
  belongs_to :projekt_evaluation
  belongs_to :projekt_phase

  enum :status, {
    pending: "pending",
    processing: "processing",
    completed: "completed",
    failed: "failed"
  }

  validates :projekt_evaluation, presence: true
  validates :projekt_phase, presence: true
  validates :projekt_phase_id, uniqueness: { scope: :projekt_evaluation_id }

  scope :by_phase_id, ->(id) { where(projekt_phase_id: id) }

  def ai_content?
    info = data || {}

    info["ai_stats"].present? ||
      info["evaluation_summary"].present? ||
      info["key_findings"].present?
  end

  # The themes the stored key findings were written from and that are not approved any more, as
  # { "id", "title" }. The findings show them until the AI analysis is generated again.
  def outdated_key_findings_themes
    themes = Array((data || {})["key_findings_themes"])
    return [] if themes.empty? || data["key_findings"].blank?

    approved_ids = projekt_phase.evaluation_themes.approved.where(id: themes.pluck("id")).ids
    themes.reject { approved_ids.include?(it["id"]) }
  end
end

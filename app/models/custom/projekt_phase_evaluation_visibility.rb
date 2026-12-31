class ProjektPhaseEvaluationVisibility < ApplicationRecord
  SECTION_KEYS = %w[
    kpis
    key_metrics
    phase_summary
    tone
    ranking
    ai_summary
    timeline
    label_sentiment
    user_segments
    budget_segments
    heatmap
    key_findings
    topic_clustering
    semantic_clustering
    ai_questions
    questions
    open_responses
    channels
    hours
    languages
    crosstabs
    rounds
    open_answer_themes
    themes
  ].freeze

  SECTION_COLUMNS = SECTION_KEYS.map { |k| "show_#{k}" }.freeze

  # The themes of a phase exist in two versions: the ones the analysis forms and
  # the ones somebody checked and approved. Visitors see one of them at most.
  THEMES_CHOICES = { "automatic" => "show_topic_clustering", "approved" => "show_themes" }.freeze

  belongs_to :projekt_phase

  validates :projekt_phase, presence: true
  validates :projekt_phase_id, uniqueness: true

  before_save :keep_one_version_of_themes, if: -> { show_themes && show_topic_clustering }

  def visible_sections
    SECTION_KEYS.select { |key| self["show_#{key}"] }
  end

  def any_visible?
    SECTION_COLUMNS.any? { |col| self[col] }
  end

  def include_section?(key)
    return false if key.blank?
    return false if !SECTION_KEYS.include?(key.to_s)

    self["show_#{key}"]
  end

  def themes_choice
    return "approved" if show_themes

    show_topic_clustering ? "automatic" : "none"
  end

  def themes_choice=(choice)
    THEMES_CHOICES.each { |version, column| self[column] = version == choice.to_s }
  end

  private

    # The version that was just switched on replaces the other one.
    def keep_one_version_of_themes
      only_automatic_changed = show_topic_clustering_changed? && !show_themes_changed?

      self.themes_choice = only_automatic_changed ? "automatic" : "approved"
    end
end

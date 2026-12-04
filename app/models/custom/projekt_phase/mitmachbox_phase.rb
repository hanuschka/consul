class ProjektPhase::MitmachboxPhase < ProjektPhase
  has_many :mitmachbox_participations, foreign_key: :projekt_phase_id,
    dependent: :destroy, inverse_of: :projekt_phase

  def name
    "mitmachbox_phase"
  end

  def resources_name
    "mitmachbox"
  end

  # The key figures of a Mitmachbox phase are a block of their own with a
  # visibility switch, so the footer shows them once switched on.
  def footer_hidden_evaluation_sections
    super - %w[kpis]
  end

  def default_order
    16
  end

  def admin_nav_bar_items
    %w[mitmachbox_overview mitmachbox_settings duration naming mitmachbox_questions
       mitmachbox_deployments mitmachbox_tafel mitmachbox_results evaluation]
  end

  def customizable_email_templates
    []
  end

  def subscribable?
    false
  end

  def safe_to_destroy?
    true
  end

  def remote_survey_created?
    mitmachbox_survey_id.present?
  end

  CONFIRMATION_LEVEL_KEY = "feature.mitmachbox.confirmation_level".freeze
  CONFIRMATION_LEVELS = %w[registered verified].freeze

  # Which Consul accounts count as confirmed under the "confirmation" duplicate
  # protection: any registered user, or only level-three verified ones. A phase
  # that predates the setting, or an empty value, means "registered".
  def confirmation_level
    level = settings_by_key[CONFIRMATION_LEVEL_KEY]
    level.in?(CONFIRMATION_LEVELS) ? level : "registered"
  end

  AI_OPEN_ANSWERS_KEY = "feature.mitmachbox.ai_open_answers".freeze

  # The per-phase switch for the AI analysis of free texts. Off by default, and
  # only effective where the instance has an AI at all, so the stored value
  # alone never sends a text anywhere.
  # Note: settings_by_key is memoized per instance and survives reload.
  def ai_open_answers?
    feature?("mitmachbox.ai_open_answers") && ::Ai::Settings.ai_available?
  end

  def online_answering_enabled?
    feature?("general.answer_survey_online")
  end

  def online_answering_open_for?(user)
    online_answering_enabled? && (current? || managed_by?(user))
  end

  def managed_by?(user)
    user.present? && user.has_pm_permission_to?("manage", projekt)
  end

  def answered_by?(user, survey_version_id)
    return false if user.blank? || survey_version_id.blank?

    mitmachbox_participations.exists?(user_id: user.id, survey_version_id: survey_version_id)
  end
end

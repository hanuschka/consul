class ProjektPhase::MitmachboxPhase < ProjektPhase
  START_VIEW_KEY = "selectable_setting.general.start_view".freeze
  START_VIEWS = %w[tafel formular].freeze
  SCENE_BACKDROP_KEY = "selectable_setting.general.scene_backdrop".freeze
  SCENE_BACKDROPS = %w[marktplatz fussgaengerzone park].freeze
  SCENE_BACKDROP_CONTENT_TYPES = %w[image/jpeg image/png image/webp].freeze
  SCENE_BACKDROP_MAX_SIZE = 3.megabytes

  has_many :mitmachbox_participations, foreign_key: :projekt_phase_id,
    dependent: :destroy, inverse_of: :projekt_phase

  # An own photo for the street behind the board, in place of a supplied one.
  # The admin page blurs it in the browser before it is sent.
  has_one_attached :scene_backdrop_image

  validate :scene_backdrop_image_acceptable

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

  # What the online survey opens with on a wide screen: the box on its board
  # ("tafel") or the form. A phase that predates the setting opens with the
  # board.
  def start_view
    settings_by_key[START_VIEW_KEY].presence_in(START_VIEWS) || START_VIEWS.first
  end

  # The supplied street behind the board, shown while there is no own photo.
  def scene_backdrop
    settings_by_key[SCENE_BACKDROP_KEY].presence_in(SCENE_BACKDROPS) || SCENE_BACKDROPS.first
  end

  private

    def scene_backdrop_image_acceptable
      return unless scene_backdrop_image.attached?

      blob = scene_backdrop_image.blob
      scope = "adm.projekts.phases.mitmachbox_scene"

      if SCENE_BACKDROP_CONTENT_TYPES.exclude?(blob.content_type)
        errors.add(:scene_backdrop_image, I18n.t("#{scope}.image_type"))
      elsif blob.byte_size > SCENE_BACKDROP_MAX_SIZE
        errors.add(:scene_backdrop_image,
                   I18n.t("#{scope}.image_size", megabytes: SCENE_BACKDROP_MAX_SIZE / 1.megabyte))
      end
    end
end

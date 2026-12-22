class ProjektPhase::FormularPhase < ProjektPhase
  has_one :formular, foreign_key: :projekt_phase_id, dependent: :destroy,
    inverse_of: :projekt_phase

  after_create :create_formular

  def name
    "formular_phase"
  end

  def sidebar_cta_kind
    :link
  end

  def resources_name
    "formular"
  end

  def default_order
    12
  end

  def admin_nav_bar_items
    %w[duration naming restrictions formular general_settings formular_answers formular_follow_up_emails email_templates]
  end

  def settings_in_tabs
    settings_in_duration_tab
  end

  def settings_in_duration_tab
    {
      "option.general.primary_formular_cutoff_date" => :date_field
    }
  end

  def customizable_email_templates
    [
      ["Mailer", "formular_answer_created"],
      ["NotificationServiceMailer", "new_formular_answer"]
    ]
  end

  def safe_to_destroy?
    formular.blank?
  end

  private

    def phase_specific_permission_problems(user, location)
      :submissions_limit_reached if formular.submissions_limit_reached_for?(user)
    end

    def phase_state_permission_problem(location)
      :past_regular_formular_cutoff_date if formular&.past_cutoff_date?
    end

    def create_formular
      Formular.create!(projekt_phase: self)
    end
end

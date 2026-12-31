class ProjektEvaluations::ToggleTabVisibilityService < ApplicationService
  TAB_SETTING_KEYS = {
    "poll_stats" => "feature.general.public_kpi_stats",
    "stats" => "feature.general.public_kpi_stats",
    "ai" => "feature.general.public_ai_stats"
  }.freeze

  def initialize(projekt_phase:, tab:, visible:)
    @projekt_phase = projekt_phase
    @tab = tab.to_s
    @visible = ActiveModel::Type::Boolean.new.cast(visible) ? true : false
  end

  def call
    return false if TAB_SETTING_KEYS.keys.exclude?(@tab)

    hide_themes if @tab == "ai" && !@visible

    if evaluation_completed?
      bulk_update_sections
    else
      update_phase_setting
    end
  end

  private

    # Shown only by their own switch, but nothing of a tab that is switched off
    # stays public.
    def hide_themes
      @projekt_phase.projekt_phase_evaluation_visibility&.update!(show_themes: false)
    end

    def evaluation_completed?
      evaluation = @projekt_phase.projekt_phase_evaluation

      evaluation.present? && evaluation.completed?
    end

    def bulk_update_sections
      changes = visibility_changes
      return false if changes.blank?

      record = @projekt_phase.projekt_phase_evaluation_visibility ||
        @projekt_phase.build_projekt_phase_evaluation_visibility

      record.update!(changes)
    end

    def visibility_changes
      if @tab == "poll_stats"
        { "show_poll_stats" => @visible }
      else
        switched_sections.index_with { @visible }.transform_keys { |key| "show_#{key}" }
      end
    end

    # The tab as a whole does not decide which version of the themes visitors see:
    # the automatic ones stay as they are once there are approved ones.
    def switched_sections
      return tab_sections unless @visible && approved_themes?

      tab_sections - [::PdfServices::EvaluationPdfSelection::AUTOMATIC_THEMES_SECTION]
    end

    def approved_themes?
      @projekt_phase.projekt_phase_evaluation_visibility&.show_themes ||
        ::EvaluationStatements.approved_themes?(@projekt_phase)
    end

    def tab_sections
      available = ::PdfServices::EvaluationPdfSelection.available_sections(@projekt_phase.type, phase: @projekt_phase)
      ai_sections = ::Adm::Projekts::EvaluationHelper::EVALUATION_AI_SECTIONS

      if @tab == "ai"
        available & ai_sections
      else
        available - ai_sections
      end
    end

    def update_phase_setting
      setting = @projekt_phase.settings.find_by(key: TAB_SETTING_KEYS[@tab])
      return false if setting.blank?

      setting.update!(value: @visible ? "active" : "")
    end
end

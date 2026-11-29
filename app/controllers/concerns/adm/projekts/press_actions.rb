# The project tab „Presse & Veröffentlichung“: which phases feed the figures,
# the embedded publication switches and the editable press figures. Later
# parts of the tab (graphics, ZIPs, AI texts) render into partial slots of
# press.html.erb.
#
# Included by ProjektsController, which sets @projekt (find_projekt) and
# @back_button_url. Reads are authorized with :show?, writes with :update?,
# as the evaluation actions next to it.
module Adm::Projekts::PressActions
  extend ActiveSupport::Concern

  PRESS_SCOPE = "adm.projekts.projekts.press".freeze

  def press
    authorize [:adm, :projekts, @projekt], :show?

    @press_content = press_content
    prepare_press_page
  end

  # The phases that feed figures, graphics and texts. An empty selection (or
  # one with no selectable phase) is refused with a message and stores nothing.
  def update_press_phases
    authorize [:adm, :projekts, @projekt], :update?

    press_content.select_phases!(press_phase_ids_from_params)

    redirect_to press_adm_projekts_projekt_path(@projekt), notice: t("#{PRESS_SCOPE}.content.saved")
  rescue Press::Content::EmptySelection
    redirect_to press_adm_projekts_projekt_path(@projekt), alert: t("#{PRESS_SCOPE}.sources.empty")
  end

  # Saves the press figures. A text over its limit renders the tab again (422)
  # with what was typed and the German reason; content that is not a hash is
  # refused the same way, never a 500.
  def update_press_content
    authorize [:adm, :projekts, @projekt], :update?

    @press_content = press_content
    raw = params[:content]

    unless raw.is_a?(ActionController::Parameters)
      @press_failure = t("#{PRESS_SCOPE}.content.invalid")
      return render_press_again
    end

    begin
      @press_content.save!(raw.to_unsafe_h)
    rescue ActiveRecord::RecordInvalid => e
      @press_failure = e.record.errors.full_messages.join(" ")
      return render_press_again
    end

    redirect_to press_adm_projekts_projekt_path(@projekt), notice: t("#{PRESS_SCOPE}.content.saved")
  end

  private

    def press_content
      @press_content ||= Press::Content.new(@projekt, acting_user: current_user)
    end

    def render_press_again
      prepare_press_page
      render :press, status: :unprocessable_entity, formats: :html
    end

    # Breadcrumbs and everything the embedded visibility form needs: all
    # phases (the form saves the full state, an absent phase would be reset).
    def prepare_press_page
      @projekt_phases = @projekt.projekt_phases.sorted.includes(:projekt_phase_evaluation_visibility)
      @phase_visibilities = build_phase_visibility_map(@projekt_phases)

      @breadcrumbs = [
        { name: @projekt.page&.title || @projekt.name, url: details_adm_projekts_projekt_path(@projekt) },
        { name: t("#{PRESS_SCOPE}.title") }
      ]
    end

    # An array of ids (strings from a form, integers from JSON); anything else
    # counts as no selection.
    def press_phase_ids_from_params
      ids = params[:phase_ids]
      return [] unless ids.is_a?(Array)

      ids.filter_map { |id| id.to_s if id.is_a?(String) || id.is_a?(Integer) }
    end
end

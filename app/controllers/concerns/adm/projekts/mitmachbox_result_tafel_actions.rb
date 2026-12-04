# The result board („Ergebnis-Tafel“, for a Dauertafel the „Ergebnis-Folie“)
# of a Mitmachbox phase, shown on the project's press page. The platform
# builds it from the
# released key figures of the project's surveys and renders picture and PDF;
# Consul edits its texts and figures and chooses the surveys it draws on.
# One board per platform project, so every Mitmachbox phase of a project
# shows the same one.
#
# Included by PhasesController next to MitmachboxTafelActions, whose loading
# (prepare_tafel) and tafel_project_id it uses.
# No AI: the admin writes the texts, prefilled by the platform.
module Adm::Projekts::MitmachboxResultTafelActions
  extend ActiveSupport::Concern
  include Adm::Projekts::MitmachboxErrorHandling

  RESULT_TAFEL_SCOPE = "adm.projekts.phases.mitmachbox_result_tafel".freeze
  RESULT_TAFEL_TEXT_KEYS = %w[platform_header headline dank naechste_schritte].freeze
  # The platform takes three or four figures; a fifth row never reaches it.
  RESULT_TAFEL_MAX_FIGURES = 4
  RESULT_PRESS_VARIANT = "pressefoto".freeze
  RESULT_TAFEL_FRAME = "mitmachbox_result_tafel".freeze
  # The project's own scene photo is chosen on the platform; Consul offers
  # the stock scenes only.
  RESULT_OWN_BACKDROP = "upload".freeze

  included do
    helper_method :result_stock_backdrops
  end

  # The section on its own, for the frame on the press page. A failure shows
  # its message inside the frame and leaves the rest of the page alone.
  def mitmachbox_result_tafel_section
    authorize_phase(:update?)
    return unless tafel_available_or_redirect

    client = mitmachbox_client
    project = client.projects.find(tafel_project_id(client))
    prepare_tafel(project)
    load_result_tafel(project)
    render_result_tafel_section
  rescue Mitmachbox::Error => e
    @result_tafel_error = mitmachbox_error_message(e)
    render_result_tafel_section
  end

  # Saves texts and figures. A platform refusal (422) renders the section again
  # with the typed values and the German reason; any other failure goes back
  # to the section as a flash.
  def mitmachbox_result_tafel
    authorize_phase(:update?)
    return unless tafel_available_or_redirect

    client = mitmachbox_client
    project = client.projects.find(tafel_project_id(client))
    content = result_tafel_content_from_params(foil: project["tafel_source"].to_s == "foil")

    begin
      client.project_results.update_result_tafel(project["id"], content: content)
    rescue Mitmachbox::ValidationError => e
      prepare_tafel(project)
      load_result_tafel(project)
      @result_tafel_form = content
      @result_tafel_failure = mitmachbox_error_message(e)
      render_result_tafel_section(status: :unprocessable_entity) and return
    end

    redirect_to result_tafel_return_path, notice: t("#{RESULT_TAFEL_SCOPE}.saved")
  rescue Mitmachbox::Error => e
    redirect_to result_tafel_return_path, alert: mitmachbox_error_message(e)
  end

  # The surveys whose key figures the board draws on (offered when more than
  # one has released figures).
  def mitmachbox_result_sources
    authorize_phase(:update?)
    return unless tafel_available_or_redirect

    # No survey at all would leave the board without a source, and Consul
    # cannot undo that for a board that is then unavailable.
    ids = result_source_ids_from_params
    return redirect_to(result_tafel_return_path, alert: t("#{RESULT_TAFEL_SCOPE}.sources_empty")) if ids.empty?

    client = mitmachbox_client
    client.project_results.update_sources(tafel_project_id(client), ids)

    redirect_to result_tafel_return_path, notice: t("#{RESULT_TAFEL_SCOPE}.sources_saved")
  rescue Mitmachbox::Error => e
    redirect_to result_tafel_return_path, alert: mitmachbox_error_message(e)
  end

  # As the board's preview: any failure is a 503 without a body, so the <img>
  # fails and the section shows its fallback text.
  def mitmachbox_result_tafel_preview
    authorize_phase(:update?)
    return head :service_unavailable unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?

    client = mitmachbox_client
    send_data client.project_results.result_tafel_png(tafel_project_id(client)), type: "image/png", disposition: "inline"
  rescue Mitmachbox::Error
    head :service_unavailable
  end

  def mitmachbox_result_tafel_pdf
    authorize_phase(:update?)
    return unless tafel_available_or_redirect

    client = mitmachbox_client
    id = tafel_project_id(client)
    pdf = tafel_foil? ? client.project_results.result_foil_pdf(id) : client.project_results.result_tafel_pdf(id)

    stem = tafel_foil? ? "ergebnis-folie" : "ergebnis-tafel"
    send_data pdf, filename: mitmachbox_download_filename(stem, "pdf"), type: "application/pdf"
  rescue Mitmachbox::Error => e
    redirect_to result_tafel_return_path, alert: mitmachbox_error_message(e)
  end

  # „Bild mit Box“: the result board with the box on its post, as the preview
  # shows it, to save (not for a foil).
  def mitmachbox_result_box_image
    authorize_phase(:update?)
    return unless tafel_available_or_redirect

    client = mitmachbox_client
    png = client.project_results.result_tafel_png(tafel_project_id(client))

    send_data png, filename: mitmachbox_download_filename("bild-mit-box", "png"), type: "image/png"
  rescue Mitmachbox::Error => e
    redirect_to result_tafel_return_path, alert: mitmachbox_error_message(e)
  end

  # The press photo: the board with the box in a street scene. A backdrop the
  # platform did not offer (or the project's own upload, chosen in the
  # platform only) is left out, so the platform takes the project's scene.
  def mitmachbox_result_press_photo
    authorize_phase(:update?)
    return unless tafel_available_or_redirect

    client = mitmachbox_client
    id = tafel_project_id(client)
    png = client.project_results.social_graphic_png(id, RESULT_PRESS_VARIANT, backdrop: result_press_backdrop(client, id))

    send_data png, filename: mitmachbox_download_filename("pressefoto", "png"), type: "image/png"
  rescue Mitmachbox::Error => e
    redirect_to result_tafel_return_path, alert: mitmachbox_error_message(e)
  end

  private

    def render_result_tafel_section(status: :ok)
      render :mitmachbox_result_tafel_section, layout: false, status: status
    end

    # Back to the board: the frame after a request from inside it, else the
    # press page at the frame (a download that failed is a full page request).
    def result_tafel_return_path
      return mitmachbox_result_tafel_section_adm_projekts_phase_path(@projekt_phase) if turbo_frame_request?

      press_adm_projekts_projekt_path(@projekt_phase.projekt, anchor: RESULT_TAFEL_FRAME)
    end

    # For the section, once per render: sets
    # @result_tafel (the platform's board), @project_results (its sources, also
    # while the board is unavailable: a selection that leaves no survey must
    # be changeable) and, when the board is available, @result_social, or
    # @result_tafel_unreachable. A failure leaves the rest of the tab usable.
    def load_result_tafel(project)
      @result_tafel = nil
      @project_results = nil
      @result_social = nil
      @result_tafel_unreachable = false
      @result_survey_titles = result_survey_titles
      @result_press_values = result_press_values

      results = mitmachbox_client.project_results
      board = results.result_tafel(project["id"])
      @result_tafel = board.is_a?(Hash) ? board : { "available" => false }

      # Without the sources or the graphics the board can still be edited:
      # the source list is left out, the photo block offers its downloads
      # without a choice of backdrop.
      @project_results = result_optional_read("result sources") { results.find(project["id"]) }
      return unless @result_tafel["available"]

      @result_social = result_optional_read("social graphics") { results.social_graphics(project["id"]) }
    rescue Mitmachbox::Error => e
      Rails.logger.warn("[Mitmachbox] Reading the result board for phase ##{@projekt_phase.id} failed: #{e.class}")
      @result_tafel = nil
      @result_tafel_unreachable = true
    end

    # The platform's content shape; a foil prints no header, so none is sent.
    def result_tafel_content_from_params(foil:)
      source = params[:result_tafel]
      source = ActionController::Parameters.new unless source.is_a?(ActionController::Parameters)

      keys = foil ? RESULT_TAFEL_TEXT_KEYS - ["platform_header"] : RESULT_TAFEL_TEXT_KEYS
      content = keys.index_with { |key| result_tafel_text(source[key]) }
      content["kennzahlen"] = result_tafel_figures(source[:kennzahlen])
      content
    end

    def result_tafel_figures(rows)
      rows = rows.values if rows.is_a?(ActionController::Parameters)
      return [] unless rows.is_a?(Array)

      rows.filter_map do |row|
        next unless row.is_a?(ActionController::Parameters)

        value = result_tafel_text(row[:value])
        label = result_tafel_text(row[:label])
        { "value" => value, "label" => label } unless value.empty? && label.empty?
      end.first(RESULT_TAFEL_MAX_FIGURES)
    end

    def result_source_ids_from_params
      ids = params[:survey_ids]
      return [] unless ids.is_a?(Array)

      ids.filter_map { |id| Integer(id, exception: false) if id.is_a?(String) }.uniq
    end

    def result_optional_read(what)
      answer = yield
      answer.is_a?(Hash) ? answer : nil
    rescue Mitmachbox::Error => e
      Rails.logger.warn("[Mitmachbox] Reading #{what} for phase ##{@projekt_phase.id} failed: #{e.class}")
      nil
    end

    # The stock backdrops the platform offers for the project, in its order.
    def result_stock_backdrops(social)
      backdrops = social.is_a?(Hash) ? social["backdrops"] : nil
      options = backdrops.is_a?(Hash) ? Array(backdrops["options"]) : []

      options.filter_map { |option| option["key"].to_s.presence if option.is_a?(Hash) }.uniq - [RESULT_OWN_BACKDROP]
    end

    def result_press_backdrop(client, project_id)
      value = params[:backdrop]
      return nil unless value.is_a?(String) && value.present?

      social = result_optional_read("social graphics") { client.project_results.social_graphics(project_id) }
      result_stock_backdrops(social).include?(value) ? value : nil
    end

    # The Mitmachbox phases of this project by their platform survey: a key
    # figure is named by the phase it comes from, as everywhere in Consul.
    def result_survey_titles
      @projekt_phase.projekt.projekt_phases.where(type: "ProjektPhase::MitmachboxPhase")
                    .where.not(mitmachbox_survey_id: nil)
                    .to_h { |phase| [phase.mitmachbox_survey_id.to_s, phase.title] }
    end

    # The figures saved on the press page („Zahlen für Grafiken und Texte“),
    # offered as a starting point for the board; nil while none are saved.
    def result_press_values
      press = Press::Content.new(@projekt_phase.projekt)
      press.values.slice("headline", "dank", "kennzahlen", "naechste_schritte") if press.saved?
    end

    def result_tafel_text(value)
      value.is_a?(String) ? value.strip : ""
    end
end

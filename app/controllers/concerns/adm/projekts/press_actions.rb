# The project tab „Presse & Veröffentlichung“: which phases feed the figures,
# the embedded publication switches, the editable press figures and the
# graphics drawn from them (press_graphic), the ZIPs and the AI texts.
#
# Included by ProjektsController, which sets @projekt (find_projekt) and
# @back_button_url. Reads are authorized with :show?, writes with :update?,
# as the evaluation actions next to it.
module Adm::Projekts::PressActions
  extend ActiveSupport::Concern

  PRESS_SCOPE = "adm.projekts.projekts.press".freeze
  PRESS_TEXT_STEMS = { "press_release" => "pressemitteilung", "amtsblatt" => "amtsblatt",
                       "social_post" => "social-media-post" }.freeze
  # An edited text is cut here; the drafts are 2,500 characters at most.
  PRESS_TEXT_MAX = 10_000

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

  # One graphic as PNG: a download, or (preview=1) inline for the preview on
  # the tab. Never a 500: an unavailable graphic, a text that does not fit and
  # a renderer that fails redirect to the tab with the German reason; for the
  # preview, which an <img> loads, they answer 404, 422 and 503.
  def press_graphic
    authorize [:adm, :projekts, @projekt], :show?

    preview = params[:preview] == "1"
    variant = params[:variant].to_s
    return head(:not_found) unless Press::Graphics::VARIANTS.key?(variant)

    graphics = press_graphics
    send_data graphics.png(variant), type: "image/png", filename: graphics.filename(variant),
                                     disposition: preview ? "inline" : "attachment"
  rescue Press::Graphics::Unavailable => e
    press_graphic_failed(preview, :not_found, t("#{PRESS_SCOPE}.graphics.reasons.#{e.reason}"))
  rescue Press::Graphics::Overflow => e
    press_graphic_failed(preview, :unprocessable_entity,
                         t("#{PRESS_SCOPE}.graphics.reasons.overflow", fields: press_field_labels(e.fields)))
  rescue Press::Graphics::RendererUnavailable
    press_graphic_failed(preview, :service_unavailable, t("#{PRESS_SCOPE}.graphics.unavailable"))
  end

  # The available social squares as one ZIP. A part that cannot be drawn is
  # left out and named in fehlt.txt; with nothing to send the tab shows
  # graphics.unavailable. Never a 500.
  def press_social_zip
    authorize [:adm, :projekts, @projekt], :show?

    send_press_zip(press_packager.social)
  end

  # The press package: the drafted texts as DOCX, the infographics, the
  # caption and, with a Mitmachbox phase, the press photo.
  def press_package
    authorize [:adm, :projekts, @projekt], :show?

    send_press_zip(press_packager.press)
  end

  # Starts the AI draft of one text (kind) in the background and returns to
  # the tab, which polls press_text_status. A run that is already going is not
  # started twice; an edited text is only replaced with confirm=1. Without
  # Consul AI there is no such action (404).
  def press_text_draft
    authorize [:adm, :projekts, @projekt], :update?
    kind = press_text_kind
    return head(:not_found) unless kind

    content = press_content
    return redirect_to(press_path_for_texts, alert: t("#{PRESS_SCOPE}.no_evaluation")) unless content.evaluation_ready?

    if content.text_status(kind) == "running"
      redirect_to press_path_for_texts
    elsif press_text_edited?(content, kind) && params[:confirm] != "1"
      redirect_to press_path_for_texts, alert: t("#{PRESS_SCOPE}.texts.replace_refused")
    else
      start_press_text(content, kind)
    end
  end

  # The state of one kind for the polling button: pending (nothing yet),
  # running, completed or failed, as the button expects them.
  def press_text_status
    authorize [:adm, :projekts, @projekt], :show?
    kind = press_text_kind
    return head(:not_found) unless kind

    content = press_content
    status = { "done" => "completed", "running" => "running", "failed" => "failed" }[content.text_status(kind)]

    render json: { status: status || "pending", generated_at: content.text_entry(kind)&.dig("generated_at") }
  end

  # Saves the admin's own version of a text and checks its numbers and length
  # again, against the draft's facts and what Consul holds; never the platform.
  def update_press_text
    authorize [:adm, :projekts, @projekt], :update?
    kind = press_text_kind
    return head(:not_found) unless kind

    text = params[:text]
    return redirect_to(press_path_for_texts, alert: t("#{PRESS_SCOPE}.content.invalid")) unless text.is_a?(String)

    text = clean_press_text(text)
    content = press_content
    unverified = Press::TextDraft.new(@projekt, kind: kind, content: content)
                                 .recheck(text, snapshot: content.text_entry(kind)&.dig("facts"))
    content.save_text!(kind, text, unverified: unverified)

    redirect_to press_path_for_texts, notice: t("#{PRESS_SCOPE}.content.saved")
  end

  # The text of one kind as a Word document. 404 without a text. A stored text
  # stays downloadable without Consul AI (only drafting needs it), as in the
  # press package.
  def press_text_docx
    authorize [:adm, :projekts, @projekt], :show?
    kind = press_text_kind(require_ai: false)
    text = kind && press_content.text(kind)
    return head(:not_found) if text.blank?

    send_data Press::Docx.call(kind: kind, projekt: @projekt, text: text), type: Press::Docx::CONTENT_TYPE,
                                                                             filename: press_text_filename(kind),
                                                                             disposition: "attachment"
  rescue StandardError => e
    raise if e.is_a?(Pundit::NotAuthorizedError)

    Rails.logger.error("[Press] DOCX #{kind} of projekt ##{@projekt.id} failed: #{e.class}: #{e.message}")
    redirect_to press_path_for_texts, alert: t("#{PRESS_SCOPE}.texts.failed")
  end

  private

    # The kind of the request; nil (so: 404) for an unknown one and, unless
    # require_ai is false, whenever Consul AI is not available.
    def press_text_kind(require_ai: true)
      kind = params[:kind].to_s
      return unless Press::TextDraft::KINDS.key?(kind)

      kind if !require_ai || Ai::Settings.ai_available?
    end

    def press_path_for_texts
      press_adm_projekts_projekt_path(@projekt, anchor: "press-texts")
    end

    # The edited text as stored: valid UTF-8, no NUL byte (jsonb rejects it),
    # LF line ends, cut to PRESS_TEXT_MAX characters. The cut comes first, so
    # a huge body is not scanned.
    def clean_press_text(text)
      text.first(PRESS_TEXT_MAX * 2).scrub("").delete("\u0000").gsub(/\r\n?/, "\n").first(PRESS_TEXT_MAX)
    end

    def press_text_edited?(content, kind)
      content.text(kind).present? && content.text_entry(kind)&.dig("edited_at").present?
    end

    def press_text_filename(kind)
      "#{PRESS_TEXT_STEMS.fetch(kind)}-#{press_graphics.slug}-#{Date.current.iso8601}.docx"
    end

    # Marks the kind running with a fresh run_id and queues the job; a failure
    # to queue ends the run as failed, never a 500.
    def start_press_text(content, kind)
      run_id = SecureRandom.uuid
      # false: a run started in the meantime (a double click), nothing to queue
      return redirect_to(press_path_for_texts) unless content.start_text!(kind, run_id)

      begin
        Press::DraftTextJob.perform_later(@projekt.id, kind, run_id, current_user&.id)
      rescue StandardError => e
        Rails.logger.error("[Press] Queueing the draft #{kind} of projekt ##{@projekt.id} failed: #{e.class}: #{e.message}")
        content.fail_text!(kind, run_id)
      end

      redirect_to press_path_for_texts
    end

    def press_packager
      @press_packager ||= Press::Package.new(@projekt, content: press_content, graphics: press_graphics,
                                                       acting_user: current_user)
    end

    def send_press_zip(result)
      if result.data.nil?
        redirect_to press_adm_projekts_projekt_path(@projekt), alert: t("#{PRESS_SCOPE}.graphics.unavailable")
      else
        send_data result.data, type: "application/zip", filename: result.filename, disposition: "attachment"
      end
    end

    def press_content
      @press_content ||= Press::Content.new(@projekt, acting_user: current_user)
    end

    def press_graphics
      @press_graphics ||= Press::Graphics.new(@projekt, content: press_content)
    end

    def press_graphic_failed(preview, status, message)
      if preview
        head status
      else
        redirect_to press_adm_projekts_projekt_path(@projekt), alert: message
      end
    end

    # The German labels of the content form for the fields a graphic reports.
    def press_field_labels(fields)
      Press::Graphics.field_labels(fields)
    end

    def render_press_again
      prepare_press_page
      render :press, status: :unprocessable_entity, formats: :html
    end

    # Breadcrumbs and everything the embedded visibility form needs: all
    # phases (the form saves the full state, an absent phase would be reset).
    def prepare_press_page
      @press_content = press_content
      @press_graphics = press_graphics
      @projekt_phases = @projekt.projekt_phases.sorted
                                .includes(:projekt_phase_evaluation_visibility, :translations)
      @projekt_phases = @projekt_phases.includes(:settings) if ::Ai::Settings.ai_available?
      @phase_visibilities = build_phase_visibility_map(@projekt_phases)
      @result_tafel_phase = press_result_tafel_phase
      @insights_phases = press_insights_phases

      @breadcrumbs = [
        { name: @projekt.page&.title || @projekt.name, url: details_adm_projekts_projekt_path(@projekt) },
        { name: t("#{PRESS_SCOPE}.title") }
      ]
    end

    # The Mitmachbox phase whose result board the page shows: every phase of a
    # project shows the same board, so the first one with a survey.
    def press_result_tafel_phase
      return unless Mitmachbox.configured?

      ProjektPhase::MitmachboxPhase.where(projekt_id: @projekt.id).order(:id).find(&:remote_survey_created?)
    end

    # The Mitmachbox phases whose key figures the page offers: those with a
    # survey on the platform the user may change.
    def press_insights_phases
      return [] unless Mitmachbox.configured?

      ProjektPhase::MitmachboxPhase.where(projekt_id: @projekt.id).order(:id).select do |phase|
        phase.remote_survey_created? && Adm::Projekts::ProjektPhasePolicy.new(current_user, phase).update?
      end
    end

    # An array of ids (strings from a form, integers from JSON); anything else
    # counts as no selection.
    def press_phase_ids_from_params
      ids = params[:phase_ids]
      return [] unless ids.is_a?(Array)

      ids.filter_map { |id| id.to_s if id.is_a?(String) || id.is_a?(Integer) }
    end
end

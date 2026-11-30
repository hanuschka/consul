# The project tab „Presse & Veröffentlichung“: which phases feed the figures,
# the embedded publication switches, the editable press figures and the
# graphics drawn from them (press_graphic). The graphics sections and the
# later parts of the tab (ZIPs, AI texts) render into partial slots of
# press.html.erb.
#
# Included by ProjektsController, which sets @projekt (find_projekt) and
# @back_button_url. Reads are authorized with :show?, writes with :update?,
# as the evaluation actions next to it.
module Adm::Projekts::PressActions
  extend ActiveSupport::Concern

  PRESS_SCOPE = "adm.projekts.projekts.press".freeze
  # The parts of the teilnahme graphic, which come from the evaluation, not
  # from a field of the content form: an overflow there is named „Teilnahme“.
  PRESS_PARTICIPATION_FIELDS = %w[count unit period].freeze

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

  private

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
      fields.map do |field|
        if PRESS_PARTICIPATION_FIELDS.include?(field)
          t("#{PRESS_SCOPE}.graphics.variants.teilnahme")
        else
          t("#{PRESS_SCOPE}.content.fields.#{field}", default: field)
        end
      end.uniq.join(", ")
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

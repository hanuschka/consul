# The Tafel tab of a Mitmachbox phase: the printed project board (texts, style,
# colours, logo, picture), its preview and its print PDFs. The platform renders
# and checks; Consul edits the settings and proxies the files. One platform
# project per Consul project, so every Mitmachbox phase of a project shows the
# same board; its id is the project id of the phase's survey.
#
# Included by PhasesController next to MitmachboxPhaseActions, whose
# mitmachbox_breadcrumbs and authorize_phase it uses.
module Adm::Projekts::MitmachboxTafelActions
  extend ActiveSupport::Concern

  # [frame style, image style] for a picture of the board drawn like the
  # platform's preview, from the platform's geometry (TafelGeometry.to_h);
  # see tafel_frame_styles.
  def self.frame_styles(geometry, foil: false, uploaded: false)
    geometry = geometry.to_h
    trim = (foil ? geometry["field"] : geometry["trim"]).to_h
    radius = (foil ? geometry["field_radius"] : geometry["radius"]).to_f
    bleed = geometry["bleed"].to_f
    width = trim["w"].to_f
    height = trim["h"].to_f

    frame = "overflow: hidden; background: #fff; box-shadow: 0 0 0 1px rgb(0 0 0 / 12%), " \
            "0 1px 2px rgb(0 0 0 / 18%), 0 10px 22px rgb(0 0 0 / 30%), 0 2px 5px rgb(0 0 0 / 22%);"
    image = "max-width: 100%; height: auto; display: block;"
    return ["#{frame} border-radius: 8px;", image] unless width.positive? && height.positive?

    frame += " border-radius: #{(radius / width * 100).round(3)}% / #{(radius / height * 100).round(3)}%;"
    return [frame, image] if uploaded

    # Margins in percent refer to the width, so both offsets divide by it.
    offset = (-bleed / width * 100).round(3)
    frame += " aspect-ratio: #{width} / #{height};"
    image = "display: block; max-width: none; height: auto; " \
            "width: #{((width + 2 * bleed) / width * 100).round(3)}%; margin: #{offset}% 0 0 #{offset}%;"
    [frame, image]
  end

  include Adm::Projekts::MitmachboxErrorHandling

  TAFEL_SOURCES = %w[design upload foil].freeze
  TAFEL_FOIL_SOURCES = %w[generated upload].freeze
  TAFEL_TEXT_KEYS = %w[platform_header headline thema online_hinweis printed_url].freeze
  TAFEL_LEITFRAGEN_DEFAULT = 2
  # Only these styles have room for a picture (platform rule).
  TAFEL_PICTURE_STYLES = %w[elegant amtlich foto freundlich verspielt hintergrundbild].freeze
  TAFEL_ASSET_MAX_BYTES = 10.megabytes
  TAFEL_UPLOAD_MAX_BYTES = 50.megabytes
  TAFEL_ORDER_TEXT_KEYS = %w[delivery_address contact_name contact_phone billing_address order_reference message].freeze
  TAFEL_ORDER_REQUIRED_KEYS = %w[delivery_address contact_name].freeze
  TAFEL_ORDER_QUANTITIES = (1..10)
  TAFEL_ASSET_TYPES = {
    ".png" => "image/png", ".jpg" => "image/jpeg", ".jpeg" => "image/jpeg", ".svg" => "image/svg+xml"
  }.freeze
  # A proxy in front of the platform answers these when the platform is slow;
  # the order may have been stored all the same.
  TAFEL_ORDER_GATEWAY_STATUSES = [502, 504].freeze

  included do
    helper_method :mitmachbox_tafel_error_message, :tafel_picture_style?, :tafel_print_kind,
                  :tafel_frame_styles, :tafel_problem_text
  end

  def mitmachbox_tafel
    authorize_phase(:update?)
    @breadcrumbs = mitmachbox_breadcrumbs(t(".title"))

    return unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?

    begin
      client = mitmachbox_client
      project = client.projects.find(tafel_project_id(client))
      # A prefetch (Turbo on hover, the browser's speculation) is no visit:
      # the defaults write to the platform and wait for the real one.
      project, @tafel_defaults_applied = apply_tafel_defaults(client, project) unless tafel_prefetch?

      prepare_tafel(project)
    rescue Mitmachbox::Error => e
      @mitmachbox_error = e
    end
  end

  # Saves texts, style, colours, logo and picture in one update. A platform
  # refusal (422) renders the tab again with the typed values and the
  # platform's reasons; any other failure goes back to the tab as a flash.
  def mitmachbox_tafel_design
    authorize_phase(:update?)
    return unless tafel_available_or_redirect

    client = mitmachbox_client
    project = client.projects.find(tafel_project_id(client))
    return save_tafel_texts(client, project) if project["tafel_source"].to_s == "foil"

    style = params[:style_direction].to_s

    if style.blank?
      @breadcrumbs = mitmachbox_breadcrumbs(t("adm.projekts.phases.mitmachbox_tafel.title"))
      prepare_tafel(project, form: tafel_form_from_params(style),
                             failure: [t("adm.projekts.phases.mitmachbox_tafel.style.missing")])
      render :mitmachbox_tafel and return
    end

    unless tafel_style_keys(project).include?(style)
      redirect_to tafel_tab_path, alert: t("adm.projekts.mitmachbox.errors.generic") and return
    end

    begin
      client.projects.update(project["id"], tafel_design_attributes(project, style))
    rescue Mitmachbox::ValidationError => e
      @breadcrumbs = mitmachbox_breadcrumbs(t("adm.projekts.phases.mitmachbox_tafel.title"))
      prepare_tafel(project, form: tafel_form_from_params(style), failure: tafel_failure_lines(e))
      render :mitmachbox_tafel and return
    end

    redirect_to tafel_tab_path, notice: t("adm.projekts.phases.mitmachbox_tafel.saved")
  rescue Mitmachbox::Error => e
    redirect_to tafel_tab_path, alert: tafel_error_alert(e)
  end

  # Chooses what the board prints (tafel_source) or, for the foil project,
  # whether it prints the generated or an uploaded foil (foil_source). The
  # platform refuses an upload source without a stored file.
  def mitmachbox_tafel_source
    authorize_phase(:update?)
    return unless tafel_available_or_redirect

    attributes = tafel_source_attributes
    if attributes.nil?
      redirect_to tafel_tab_path, alert: t("adm.projekts.mitmachbox.errors.generic") and return
    end

    client = mitmachbox_client
    id = tafel_project_id(client)
    # The platform switches to a finished board only with its PDF (no_upload)
    # and switches by itself when one is uploaded: until then the tab only
    # shows the upload, the designed board stays in force.
    if (attributes[:tafel_source] == "upload" && client.projects.find(id)["tafel_upload"].blank?) ||
       (attributes[:foil_source] == "upload" && client.projects.find(id)["foil_upload"].blank?)
      redirect_to tafel_upload_tab_path and return
    end

    client.projects.update(id, attributes)

    redirect_to tafel_tab_path, notice: t("adm.projekts.phases.mitmachbox_tafel.saved")
  rescue Mitmachbox::Error => e
    redirect_to tafel_tab_path, alert: tafel_error_alert(e)
  end

  # Drafts the board texts and a style with the Consul AI and renders the tab
  # with the draft in the form. Nothing is saved: the admin checks the draft and
  # saves it with the form. Colours, logo, picture and address stay as the
  # platform holds them.
  def mitmachbox_tafel_draft
    authorize_phase(:update?)
    return unless tafel_available_or_redirect

    unless Ai::Settings.ai_available?
      redirect_to tafel_tab_path, alert: t("adm.projekts.mitmachbox.errors.generic") and return
    end

    client = mitmachbox_client
    survey = client.surveys.find(@projekt_phase.mitmachbox_survey_id)
    project = client.projects.find(tafel_project_id(client, survey))

    draft = Mitmachbox::DraftTafelTexts.call(
      projekt_phase: @projekt_phase, limits: tafel_limits(project), questions: tafel_question_prompts(client, survey)
    )

    @breadcrumbs = mitmachbox_breadcrumbs(t("adm.projekts.phases.mitmachbox_tafel.title"))
    prepare_tafel(project, form: tafel_form_from_draft(project, draft))
    flash.now[:notice] = t("adm.projekts.phases.mitmachbox_tafel.draft.applied")
    render :mitmachbox_tafel
  rescue Mitmachbox::DraftTafelTexts::Unavailable
    redirect_to tafel_tab_path, alert: t("adm.projekts.phases.mitmachbox_tafel.draft.unavailable")
  rescue Mitmachbox::Error => e
    redirect_to tafel_tab_path, alert: tafel_error_alert(e)
  end

  # The picture the <img> of the tab loads. Whatever the platform answers
  # other than the image (no design yet, no Chrome, a foreign project) is a
  # 503 without a body, so the <img> fails and the tab shows its fallback text.
  def mitmachbox_tafel_preview
    authorize_phase(:update?)
    return head :service_unavailable unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?

    client = mitmachbox_client
    png = tafel_foil? ? client.projects.foil_png(tafel_project_id(client)) : client.projects.tafel_png(tafel_project_id(client))

    send_data png, type: "image/png", disposition: "inline"
  rescue Mitmachbox::Error
    head :service_unavailable
  end

  # One style card of the style choice as PNG, drawn by the platform. The
  # card depends only on style, colours, logo and Kopfzeile; the view puts
  # those into the URL, so the browser may keep it.
  def mitmachbox_tafel_style_preview
    authorize_phase(:update?)
    return head :service_unavailable unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?
    return head :not_found unless params[:style].to_s.match?(/\A[a-z_]+\z/)

    cache_key = ["mitmachbox_tafel_style", @projekt_phase.id, params[:style].to_s, params[:v].to_s]
    png = Rails.cache.fetch(cache_key, expires_in: 1.hour) do
      client = mitmachbox_client
      client.projects.style_png(tafel_project_id(client), params[:style].to_s)
    end

    expires_in 1.hour, public: false
    send_data png, type: "image/png", disposition: "inline"
  rescue Mitmachbox::NotFoundError
    head :not_found
  rescue Mitmachbox::Error
    head :service_unavailable
  end

  def mitmachbox_tafel_pdf
    authorize_phase(:update?)
    return unless tafel_available_or_redirect

    client = mitmachbox_client
    id = tafel_project_id(client)
    pdf = tafel_foil? ? client.projects.foil_pdf(id) : client.projects.tafel_pdf(id)

    send_data pdf, filename: mitmachbox_download_filename(tafel_foil? ? "folie" : "tafel", "pdf"),
                   type: "application/pdf"
  rescue Mitmachbox::Error => e
    redirect_to tafel_tab_path, alert: tafel_error_alert(e)
  end

  def mitmachbox_tafel_template
    authorize_phase(:update?)
    return unless tafel_available_or_redirect

    client = mitmachbox_client
    id = tafel_project_id(client)
    pdf = tafel_foil? ? client.projects.foil_template_pdf(id) : client.projects.tafel_template_pdf(id)

    send_data pdf, filename: mitmachbox_download_filename(tafel_foil? ? "folien-vorlage" : "vorlage", "pdf"),
                   type: "application/pdf"
  rescue Mitmachbox::Error => e
    redirect_to tafel_tab_path, alert: tafel_error_alert(e)
  end

  # POST uploads a logo or picture, DELETE removes one.
  def mitmachbox_tafel_asset
    authorize_phase(:update?)
    return unless tafel_available_or_redirect

    request.delete? ? remove_tafel_asset : add_tafel_asset
  rescue Mitmachbox::Error => e
    redirect_to tafel_tab_path, alert: tafel_error_alert(e)
  end

  # POST sends a finished PDF (board, or foil with kind=foil) to the platform's
  # check, DELETE drops the stored one; the platform then prints the design
  # (or the generated foil) again. A refused file leaves the previous upload
  # and its report on the tab.
  def mitmachbox_tafel_upload
    authorize_phase(:update?)
    return unless tafel_available_or_redirect

    request.delete? ? remove_tafel_upload : add_tafel_upload
  rescue Mitmachbox::Error => e
    redirect_to request.delete? ? tafel_tab_path : tafel_upload_tab_path, alert: tafel_error_alert(e)
  end

  # Orders the print (board, or foil for a foil project) with the acting editor
  # as orderer; the platform sends the confirmation to the editor's email. The
  # kind comes from the project, never from the request. Missing input and a
  # platform refusal (422) render the tab again with the dialog open and the
  # typed values. No answer in time (the platform renders the PDF before it
  # answers) may still mean a stored order: the tab and its list are loaded
  # again with a warning not to order twice. Any other failure goes back to the
  # tab as a flash.
  def mitmachbox_tafel_order
    authorize_phase(:update?)
    return unless tafel_available_or_redirect

    client = mitmachbox_client
    project = client.projects.find(tafel_project_id(client))
    form = tafel_order_form_from_params
    result = params[:result] == "1"

    problems = tafel_order_problems(form)
    render_tafel_order_failure(project, form, problems, result: result) and return if problems.any?

    begin
      order = client.print_orders.create(project["id"], tafel_order_attributes(project, form, result: result))
    rescue Mitmachbox::ValidationError => e
      render_tafel_order_failure(project, form, tafel_failure_lines(e), result: result) and return
    rescue Mitmachbox::Error => e
      raise unless tafel_order_maybe_placed?(e)

      redirect_to tafel_order_return_path, alert: t("adm.projekts.phases.mitmachbox_tafel.orders.maybe_created") and return
    end

    redirect_to tafel_order_return_path, notice: t("adm.projekts.phases.mitmachbox_tafel.orders.created",
                                                   number: order["number"], email: current_user.email)
  rescue Mitmachbox::Error => e
    redirect_to tafel_order_return_path, alert: tafel_error_alert(e)
  end

  private

    def tafel_tab_path
      mitmachbox_tafel_adm_projekts_phase_path(@projekt_phase)
    end

    # The tab with the upload area open, also while the design (or the
    # generated foil) is still in force.
    def tafel_upload_tab_path
      mitmachbox_tafel_adm_projekts_phase_path(@projekt_phase, choose: "upload")
    end

    # The result board is ordered from its section on the press page.
    def tafel_order_return_path
      params[:result] == "1" ? result_tafel_return_path : tafel_tab_path
    end

    # Turbo 8 marks its link prefetch with X-Sec-Purpose, browsers their own
    # prefetch and prerender with Sec-Purpose ("prefetch", "prefetch;prerender").
    def tafel_prefetch?
      [request.headers["X-Sec-Purpose"], request.headers["Sec-Purpose"]].any? do |purpose|
        purpose.to_s.split(/[;,]/).map(&:strip).include?("prefetch")
      end
    end

    # The request went out and no answer came (timeout, dropped connection, a
    # proxy that gave up waiting): the platform may have stored the order.
    def tafel_order_maybe_placed?(error)
      error.is_a?(Mitmachbox::ConnectionError) ||
        (error.is_a?(Mitmachbox::ApiError) && TAFEL_ORDER_GATEWAY_STATUSES.include?(error.http_status.to_i))
    end

    # Redirects to the overview, where the survey is set up, and answers false.
    def tafel_available_or_redirect
      return true if Mitmachbox.configured? && @projekt_phase.remote_survey_created?

      redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase)
      false
    end

    DOWNLOAD_UMLAUTS = {
      "ä" => "ae", "ö" => "oe", "ü" => "ue", "Ä" => "Ae", "Ö" => "Oe", "Ü" => "Ue", "ß" => "ss"
    }.freeze

    # "pressefoto-spielplatz-sued-2026-12-04.png": what the file shows, the
    # project and the German date, so a download still says what it is in a
    # newsroom's inbox.
    def mitmachbox_download_filename(stem, extension)
      project = @projekt_phase.projekt.title.to_s.gsub(/[äöüÄÖÜß]/, DOWNLOAD_UMLAUTS).parameterize
      "#{[stem, project.presence, Mitmachbox.time_zone.today.iso8601].compact.join('-')}.#{extension}"
    end

    # The files of a foil project are the foil's, not the A2 board's.
    def tafel_foil?
      params[:kind] == "foil"
    end

    def tafel_project_id(client, survey = nil)
      survey ||= client.surveys.find(@projekt_phase.mitmachbox_survey_id)
      id = survey.dig("project", "id")
      raise Mitmachbox::NotFoundError, "Survey without a project" if id.blank?

      id
    end

    # [project, applied]: after :applied the form must show the new state.
    # A platform refusal of the defaults leaves the tab usable, an admin can
    # fill the board by hand.
    def apply_tafel_defaults(client, project)
      result = Mitmachbox::TafelDefaults.call(projekt_phase: @projekt_phase, project: project, client: client)
      return [project, false] unless result == :applied

      [client.projects.find(project["id"]), true]
    rescue Mitmachbox::ValidationError => e
      Rails.logger.warn("[Mitmachbox] Board defaults refused for phase #{@projekt_phase.id}: #{e.api_code}")

      [client.projects.find(project["id"]), false]
    end

    def prepare_tafel(project, form: nil, failure: nil, order_form: nil, order_failure: nil)
      @tafel_project = project
      @tafel_form = form || tafel_form_from_project(project)
      @tafel_failure = failure
      # A drafted or refused form holds values the platform does not have.
      @tafel_form_unsaved = form.present?
      @tafel_shared = ProjektPhase::MitmachboxPhase.where(projekt_id: @projekt_phase.projekt_id).count > 1
      load_tafel_orders(project)
      @tafel_order_defaults = tafel_order_form_from_defaults
      @tafel_order_form = order_form || @tafel_order_defaults
      @tafel_order_result = false
      @tafel_order_failure = order_failure
      @tafel_order_open = order_failure.present?
    end

    # The previous orders and the platform's options, loaded once per page
    # view. A failure leaves the tab usable and shows its message in the
    # orders section.
    def load_tafel_orders(project)
      @tafel_orders = []
      @tafel_order_options = nil
      @tafel_orders_error = nil

      result = mitmachbox_client.print_orders.list(project["id"])
      @tafel_orders = Array(result["data"])
      @tafel_order_options = result["options"].to_h
    rescue Mitmachbox::Error => e
      @tafel_orders_error = mitmachbox_tafel_error_message(e)
    end

    # What the platform prints for this project: the foil for a foil project,
    # else the board; with result: the result foil or the result board.
    def tafel_print_kind(project, result: false)
      kind = project["tafel_source"].to_s == "foil" ? "foil" : "tafel"
      result ? "result_#{kind}" : kind
    end

    def tafel_order_form_from_defaults
      defaults = @tafel_order_options.to_h["defaults"].to_h

      TAFEL_ORDER_TEXT_KEYS.index_with { |key| defaults[key].to_s }
                           .merge("quantity" => "1")
    end

    def tafel_order_form_from_params
      TAFEL_ORDER_TEXT_KEYS.index_with { |key| params[key].to_s.gsub("\r\n", "\n").strip }
                           .merge("quantity" => params[:quantity].to_s.strip)
    end

    # The dialog's own checks; the platform's limits (length, readiness of the
    # board) are checked there and come back as a refusal.
    def tafel_order_problems(form)
      messages = "adm.projekts.phases.mitmachbox_tafel.orders.errors"
      problems = []
      problems << t("#{messages}.required") if TAFEL_ORDER_REQUIRED_KEYS.any? { |key| form[key].blank? }
      problems << t("#{messages}.quantity") unless TAFEL_ORDER_QUANTITIES.cover?(tafel_order_quantity(form))
      problems
    end

    def tafel_order_quantity(form)
      Integer(form["quantity"], 10, exception: false)
    end

    def tafel_order_attributes(project, form, result: false)
      attributes = { kind: tafel_print_kind(project, result: result), quantity: tafel_order_quantity(form) }
      TAFEL_ORDER_TEXT_KEYS.each { |key| attributes[key.to_sym] = form[key] if form[key].present? }
      attributes
    end

    # result: the refusal came from the result board's dialog, which then
    # opens again instead of the board's.
    #
    # Without that dialog on the page (the key figures were withdrawn in the
    # meantime, ordering went off) nothing could show the reason: the tab
    # opens with it as the flash.
    def render_tafel_order_failure(project, form, lines, result: false)
      @breadcrumbs = mitmachbox_breadcrumbs(t("adm.projekts.phases.mitmachbox_tafel.title"))
      prepare_tafel(project, order_form: form, order_failure: lines)
      load_result_tafel(project) if result
      return redirect_to(result_tafel_return_path, alert: Array(lines).join(" ")) if result && !tafel_result_dialog?(project)

      @tafel_order_result = result
      return render_result_tafel_section(status: :unprocessable_entity) if result

      render :mitmachbox_tafel
    end

    # Whether the result section renders its order dialog (as
    # _result_tafel.html.erb decides), after prepare_tafel.
    def tafel_result_dialog?(project)
      return false if @result_tafel_unreachable || !@result_tafel.to_h["available"]
      return false unless @tafel_order_options.to_h["enabled"] && @tafel_orders_error.blank?

      @tafel_order_options.to_h["kinds"].to_h[tafel_print_kind(project, result: true)].present?
    end

    def tafel_form_from_project(project)
      content = project["content"].to_h
      design = project["design"].to_h
      leitfragen = Array(content["leitfragen"]).map(&:to_s)
      count = tafel_limits(project).fetch("leitfragen", TAFEL_LEITFRAGEN_DEFAULT).to_i

      {
        content: content.slice(*TAFEL_TEXT_KEYS).transform_values(&:to_s).merge("dauer_minuten" => content["dauer_minuten"].to_s),
        leitfragen: leitfragen.first(count).fill("", leitfragen.size...count),
        style: project["style_direction"].presence || design["template"].to_s,
        primary: project.dig("brand_colors", "primary").to_s,
        secondary: project.dig("brand_colors", "secondary").to_s,
        logo_asset_id: design["logo_asset_id"].to_s,
        image_asset_id: design["image_asset_id"].to_s
      }
    end

    # The loaded board with the drafted texts and style in place of its own.
    # The address is not drafted and stays; a style the platform does not offer
    # leaves the board's style.
    def tafel_form_from_draft(project, draft)
      form = tafel_form_from_project(project)
      count = form[:leitfragen].size
      style = tafel_style_keys(project).include?(draft.style_direction) ? draft.style_direction : form[:style]
      content = draft.content
      leitfragen = Array(content["leitfragen"]).map(&:to_s)

      form.merge(
        content: form[:content].merge(content.slice(*(TAFEL_TEXT_KEYS - %w[printed_url])).transform_values(&:to_s))
                                .merge("dauer_minuten" => content["dauer_minuten"].to_s),
        leitfragen: leitfragen.first(count).fill("", leitfragen.size...count),
        style: style
      )
    end

    # The German prompts of the survey's current version (the draft when there
    # is none), in survey order.
    def tafel_question_prompts(client, survey)
      version_ref = survey["current_version"].presence || survey["draft_version"].presence
      return [] if version_ref.nil?

      detail = client.versions.find(survey["id"], version_ref["id"])
      Array(detail["questions"]).each_with_index
        .sort_by { |question, index| [question["position"].to_i, index] }
        .map { |question, _index| question["prompt"].to_s }
    end

    def tafel_form_from_params(style)
      content = params[:content].respond_to?(:permit) ? params[:content] : ActionController::Parameters.new

      {
        content: TAFEL_TEXT_KEYS.index_with { |key| content[key].to_s }.merge("dauer_minuten" => content[:dauer_minuten].to_s),
        leitfragen: Array(content[:leitfragen]).map(&:to_s),
        style: style,
        primary: brand_color_param(:primary),
        secondary: brand_color_param(:secondary),
        logo_asset_id: design_param(:logo_asset_id),
        image_asset_id: design_param(:image_asset_id)
      }
    end

    def tafel_limits(project)
      project["content_limits"].to_h
    end

    def tafel_style_keys(project)
      Array(project["style_directions"]).filter_map { |direction| direction["key"] }
    end

    def tafel_picture_style?(key)
      key.to_s.in?(TAFEL_PICTURE_STYLES)
    end

    # Inline styles of a picture of the board drawn like the platform's
    # preview: cut at the trim with the board's round corners, a hairline and
    # a shadow lift it off the page. A generated board or foil comes with its
    # bleed, which the frame cuts off; an uploaded file is shown as it is.
    # [frame style, image style].
    def tafel_frame_styles(foil: false, uploaded: false)
      Adm::Projekts::MitmachboxTafelActions.frame_styles(@tafel_project["geometry"].to_h, foil: foil, uploaded: uploaded)
    end

    # Blank texts go as empty strings: the platform clears the field then.
    # The design is replaced as a whole on the platform, so what Consul does
    # not manage (the logo strip) is carried over from the loaded project.
    def tafel_design_attributes(project, style)
      attributes = {
        content: tafel_content_attributes,
        design: tafel_design_hash(project, style),
        style_direction: style
      }

      primary = brand_color_param(:primary)
      return attributes if primary.blank?

      secondary = brand_color_param(:secondary)
      attributes[:brand_colors] = secondary.present? ? { primary: primary, secondary: secondary } : { primary: primary }
      attributes
    end

    def tafel_content_attributes
      content = params[:content].respond_to?(:permit) ? params[:content] : ActionController::Parameters.new
      attributes = TAFEL_TEXT_KEYS.index_with { |key| content[key].to_s.strip }
      attributes[:leitfragen] = Array(content[:leitfragen]).map { |text| text.to_s.strip }.compact_blank
      attributes[:dauer_minuten] = tafel_duration(content[:dauer_minuten])
      attributes.symbolize_keys
    end

    # An integer, nil for none; anything else goes as typed for the platform
    # to refuse with its own reason.
    def tafel_duration(value)
      value = value.to_s.strip
      return if value.blank?

      Integer(value, 10, exception: false) || value
    end

    def tafel_design_hash(project, style)
      design = { template: style }

      logo = Integer(design_param(:logo_asset_id), 10, exception: false)
      design[:logo_asset_id] = logo if logo

      image = Integer(design_param(:image_asset_id), 10, exception: false)
      design[:image_asset_id] = image if image && tafel_picture_style?(style)

      strip = Array(project["design"].to_h["strip_logo_asset_ids"])
      design[:strip_logo_asset_ids] = strip if strip.any?
      design
    end

    def brand_color_param(key)
      colors = params[:brand_colors]
      colors.respond_to?(:permit) ? colors[key].to_s.strip : ""
    end

    def design_param(key)
      design = params[:design]
      design.respond_to?(:permit) ? design[key].to_s.strip : ""
    end

    def add_tafel_asset
      file = params[:file]
      messages = "adm.projekts.phases.mitmachbox_tafel.assets"
      content_type = file.respond_to?(:original_filename) && TAFEL_ASSET_TYPES[File.extname(file.original_filename.to_s).downcase]

      if content_type.blank?
        redirect_to tafel_tab_path, alert: t("#{messages}.wrong_type") and return
      elsif file.size > TAFEL_ASSET_MAX_BYTES
        redirect_to tafel_tab_path, alert: t("#{messages}.too_large") and return
      end

      client = mitmachbox_client
      width, height = content_type == "image/svg+xml" ? [] : Mitmachbox::ImageSize.of_path(file.tempfile.path)
      file.tempfile.rewind
      client.projects.upload_asset(tafel_project_id(client), io: file.tempfile, filename: file.original_filename,
                                                              content_type: content_type, width: width, height: height)

      redirect_to tafel_tab_path, notice: t("#{messages}.uploaded")
    end

    # nil for a value the platform has no such source for.
    def tafel_source_attributes
      if params.key?(:foil_source)
        source = params[:foil_source].to_s
        { foil_source: source } if TAFEL_FOIL_SOURCES.include?(source)
      else
        source = params[:tafel_source].to_s
        { tafel_source: source } if TAFEL_SOURCES.include?(source)
      end
    end

    def add_tafel_upload
      file = params[:file]
      messages = "adm.projekts.phases.mitmachbox_tafel.upload"
      pdf = file.respond_to?(:original_filename) && File.extname(file.original_filename.to_s).casecmp?(".pdf")

      if !pdf
        redirect_to tafel_upload_tab_path, alert: t("#{messages}.wrong_type") and return
      elsif file.size > TAFEL_UPLOAD_MAX_BYTES
        redirect_to tafel_upload_tab_path, alert: t("#{messages}.too_big") and return
      end

      client = mitmachbox_client
      id = tafel_project_id(client)
      file.tempfile.rewind
      if tafel_foil?
        client.projects.upload_foil(id, io: file.tempfile, filename: file.original_filename)
      else
        client.projects.upload_tafel(id, io: file.tempfile, filename: file.original_filename)
      end

      redirect_to tafel_tab_path
    end

    def remove_tafel_upload
      client = mitmachbox_client
      id = tafel_project_id(client)
      tafel_foil? ? client.projects.delete_foil_upload(id) : client.projects.delete_tafel_upload(id)

      removed = tafel_foil? ? "removed_foil" : "removed"
      redirect_to tafel_tab_path, notice: t("adm.projekts.phases.mitmachbox_tafel.upload.#{removed}")
    end

    # A foil prints the Dauertafel's look: only its texts belong to the
    # project. A refusal renders the tab again with the typed texts.
    def save_tafel_texts(client, project)
      client.projects.update(project["id"], content: tafel_content_attributes)

      redirect_to tafel_tab_path, notice: t("adm.projekts.phases.mitmachbox_tafel.saved")
    rescue Mitmachbox::ValidationError => e
      @breadcrumbs = mitmachbox_breadcrumbs(t("adm.projekts.phases.mitmachbox_tafel.title"))
      prepare_tafel(project, form: tafel_form_from_params(project["style_direction"].to_s),
                             failure: tafel_failure_lines(e))
      render :mitmachbox_tafel
    end

    def remove_tafel_asset
      asset_id = params[:asset_id].to_s
      unless asset_id.match?(/\A\d+\z/)
        redirect_to tafel_tab_path, alert: t("adm.projekts.mitmachbox.errors.not_found") and return
      end

      client = mitmachbox_client
      client.projects.delete_asset(tafel_project_id(client), asset_id)

      redirect_to tafel_tab_path, notice: t("adm.projekts.phases.mitmachbox_tafel.assets.removed")
    end

    # A String for one line, an Array (heading plus list) when the platform
    # names reasons; Kern::FlashComponent renders both.
    def tafel_error_alert(error)
      lines = tafel_failure_lines(error)

      lines.one? ? lines.first : lines
    end

    # The message, then the platform's reasons as a list, unless the message
    # already quotes them (the texts of MitmachboxErrorMessages::DETAIL_TEXTS).
    def tafel_failure_lines(error)
      message = mitmachbox_tafel_error_message(error)
      return [message] if tafel_message_quotes_details?(error)

      reasons = error.details.is_a?(Hash) ? Array(error.details["errors"]).map(&:to_s).compact_blank : []
      [message, *reasons.map { |reason| tafel_problem_text(reason) }]
    end

    # The platform names the board's texts in its own words ("Thema"); the
    # tab names them as its form does ("Worum es geht").
    TAFEL_PLATFORM_FIELD_NAMES = {
      "Kopfzeile" => "platform_header", "Überschrift" => "headline", "Thema" => "thema",
      "Online-Hinweis" => "online_hinweis", "Gedruckte Adresse" => "printed_url"
    }.freeze
    TAFEL_MISSING_TEXT = /\A(?<name>.+?) fehlt: ohne sie lässt sich die Tafel nicht drucken\.\z/
    TAFEL_TOO_LONG_TEXT = /\A(?<name>.+?) darf höchstens (?<limit>\d+) Zeichen lang sein\.\z/

    # One line of the platform's open points or reasons, the field named as
    # in the form; any other line as the platform sent it.
    def tafel_problem_text(text)
      text = text.to_s
      scope = "adm.projekts.phases.mitmachbox_tafel"

      if (match = TAFEL_MISSING_TEXT.match(text)) && (key = TAFEL_PLATFORM_FIELD_NAMES[match[:name]])
        t("#{scope}.problems.missing", field: t("#{scope}.fields.#{key}"))
      elsif (match = TAFEL_TOO_LONG_TEXT.match(text)) && (key = TAFEL_PLATFORM_FIELD_NAMES[match[:name]])
        t("#{scope}.problems.too_long", field: t("#{scope}.fields.#{key}"), limit: match[:limit])
      else
        text
      end
    end

    def tafel_message_quotes_details?(error)
      key = Adm::Projekts::MitmachboxErrorMessages::API_ERROR_MESSAGE_KEYS[error.api_code]
      Adm::Projekts::MitmachboxErrorMessages::DETAIL_TEXTS.key?(key)
    end

    # Codes with a text of their own (for the result board) that the project
    # board still answers with the platform's message: it names the block
    # that does not fit, says that this project prints no foil (the result
    # foil's text would name the wrong one), or names the size of the refused
    # page against the one the chosen kind needs.
    PLATFORM_TEXT_CODES = %w[tafel_text_overflow not_a_foil_project tafel_format].freeze

    # The text of a known code (the board-specific one for a foreign project),
    # else the German message the platform sends for a 422, else the generic
    # text of the error class.
    def mitmachbox_tafel_error_message(error)
      return t("adm.projekts.mitmachbox.errors.tafel_foreign_project") if error.api_code == "foreign_project"

      if error.is_a?(Mitmachbox::ValidationError) && error.api_message.present? &&
         (PLATFORM_TEXT_CODES.include?(error.api_code) ||
          Adm::Projekts::MitmachboxErrorMessages::API_ERROR_MESSAGE_KEYS.exclude?(error.api_code))
        return error.api_message
      end

      mitmachbox_error_message(error)
    end
end

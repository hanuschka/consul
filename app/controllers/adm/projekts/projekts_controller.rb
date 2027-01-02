class Adm::Projekts::ProjektsController < Adm::Projekts::BaseController
  include Adm::Projekts::PhaseEvaluationLoading
  include Adm::Projekts::PressActions
  include Adm::Projekts::ArchiveActions

  PROJEKT_IMAGE_MAX_FILE_SIZE_MB = 40

  # Switches on the visibility page, in display order. The first six are
  # `projekts` columns (see Projekt::KEY_TO_COLUMN); the rest are
  # projekt_settings rows.
  VISIBILITY_SETTINGS = %i[
    show_in_overview_page
    show_in_overview_page_navigation
    show_in_homepage
    show_in_navigation
    show_in_sidebar_filter
    show_in_individual_list
    show_related_projekt_link
    allow_indexing
    consider_underway
  ].freeze

  before_action :find_projekt, only: [:details, :visibility, :projekt_managers, :map, :phases, :images, :documents, :evaluation, :press, :update_press_content, :update_press_phases, :press_graphic, :press_social_zip, :press_package, :press_text_draft, :press_text_status, :update_press_text, :press_text_docx, :report_summary, :evaluation_phase, :poll_answer_participation, :poll_answer_crossectional, :evaluation_visibility, :update_evaluation_visibility, :toggle_evaluation_section_visibility, :toggle_evaluation_tab_visibility, :generate_evaluation, :evaluation_status, :regenerate_phase_evaluation, :regenerate_phase_regular_stats, :regenerate_phase_ai_stats, :phase_evaluation_status, :evaluation_pdf_options, :evaluation_pdf, :archive_pdf, :update, :destroy, :toggle_activated, :update_default_phase, :notify_reviewers, :toggle_hide_content_background, :convert_to_new_content_block_mode, :update_color, :update_taxonomy, :update_image, :update_image_ai_generated, :update_image_credits, :delete_image, :generate_image, :generate_image_status, :copy, :copy_status, :whatsapp, :whatsapp_broadcast]
  before_action :set_back_button_url, only: [:details, :visibility, :projekt_managers, :map, :phases, :images, :documents, :evaluation, :press, :update_press_content, :update_press_phases]
  before_action :process_tags, only: [:update]

  def list
    authorize Projekt, :index?, policy_class: Adm::Projekts::ProjektPolicy

    default_order = Arel.sql("projekts.content_updated_at DESC NULLS LAST, projekts.created_at DESC")
    base_scope = ProjektsQuery.call(policy_scope([:adm, :projekts, Projekt]).reorder(default_order), params)
    @pagy, @projekts = pagy(base_scope, limit: 10)

    @name_header_options = { sort: true, search: true }
    @start_date_header_options = { sort: true }
    @end_date_header_options = { sort: true }
  end

  def new
    authorize [:adm, :projekts, Projekt], :create?

    @breadcrumbs = [
      { name: t(".title") }
    ]
  end

  def create
    authorize [:adm, :projekts, Projekt], :create?
    @projekt = Projekt.new(create_params.merge(author: current_user))

    if @projekt.save
      redirect_to page_path(@projekt.page.slug), notice: t(".success")
    else
      redirect_to new_adm_projekts_projekt_path, alert: @projekt.errors.full_messages.join(", ")
    end
  end

  def copy
    authorize [:adm, :projekts, @projekt], :update?

    ::Projekts::DispatchCopy.call(source: @projekt, user: current_user)

    redirect_to adm_projekts_root_path,
      notice: t("adm.projekts.projekts.copy.started", name: @projekt.title)
  end

  def copy_status
    authorize [:adm, :projekts, @projekt], :show?

    render json: {
      status: @projekt.reported_copy_status,
      redirect_url: finished_copy_url
    }
  end

  def details
    authorize [:adm, :projekts, @projekt], :show?
    @whatsapp_subscribed_count = Whatsapp::Account.subscribed.count if ::Whatsapp.broadcast_available?
    @breadcrumbs = [
      { name: @projekt.page&.title || @projekt.name, id: "breadcrumb-projekt-name" },
      { name: t(".title") }
    ]
  end

  def visibility
    authorize [:adm, :projekts, @projekt], :show?
    @individual_groups = IndividualGroup.hard.visible
    @breadcrumbs = [
      { name: @projekt.page&.title || @projekt.name, url: details_adm_projekts_projekt_path(@projekt) },
      { name: t(".title") }
    ]
  end

  def projekt_managers
    authorize [:adm, :projekts, @projekt], :show?

    # Auto-create assignments for all projekt managers
    ProjektManager.find_each do |pm|
      pm.projekt_manager_assignments.find_or_create_by!(projekt: @projekt)
    end
    @projekt_manager_assignments = @projekt.projekt_manager_assignments.includes(projekt_manager: :user)

    @breadcrumbs = [
      { name: @projekt.page&.title || @projekt.name, url: details_adm_projekts_projekt_path(@projekt) },
      { name: t(".title") }
    ]
  end

  def map
    authorize [:adm, :projekts, @projekt], :show?
    @breadcrumbs = [
      { name: @projekt.page&.title || @projekt.name, url: details_adm_projekts_projekt_path(@projekt) },
      { name: t(".title") }
    ]
  end

  def phases
    authorize [:adm, :projekts, @projekt], :contributions?
    base_scope = policy_scope([:adm, :projekts, @projekt.projekt_phases])
      .includes(:geozone_restrictions, :age_restriction)
    @projekt_phases = ProjektPhasesQuery.call(base_scope, params)
    manage_allowed = policy([:adm, :projekts, @projekt]).update?

    unless manage_allowed
      @projekt_phases = @projekt_phases.select { |phase| helpers.visible_phase_actions(phase).any? }
    end

    @name_header_options = { search: true }

    @breadcrumbs = [
      {
        name: @projekt.page&.title || @projekt.name,
        url: (details_adm_projekts_projekt_path(@projekt) if manage_allowed)
      },
      { name: t(".title") }
    ]
  end

  def images
    authorize [:adm, :projekts, @projekt], :show?

    @assets =
      AdminAssetsQuery
        .new(images_query_params)
        .call
        .with_attached_storage_data
        .merge(policy_scope([:adm, AdminImage]))
        .preload({ projekt: :page }, user: :image)
        .page(params[:page])
        .per(24)

    @breadcrumbs = [
      { name: t("adm.menu.items.projekts"), icon: "folder", url: adm_projekts_root_path },
      { name: @projekt.page&.title || @projekt.name, url: details_adm_projekts_projekt_path(@projekt) },
      { name: t(".title") }
    ]

    render layout: !turbo_frame_request?
  end

  def documents
    authorize [:adm, :projekts, @projekt], :show?

    @assets =
      DocumentsQuery
        .new(documents_query_params)
        .call
        .page(params[:page])
        .per(24)

    @breadcrumbs = [
      { name: t("adm.menu.items.projekts"), icon: "folder", url: adm_projekts_root_path },
      { name: @projekt.page&.title || @projekt.name, url: details_adm_projekts_projekt_path(@projekt) },
      { name: t(".title") }
    ]

    render layout: !turbo_frame_request?
  end

  def evaluation
    authorize [:adm, :projekts, @projekt], :show?
    @evaluation = @projekt.projekt_evaluation

    @breadcrumbs = [
      { name: @projekt.page&.title || @projekt.name, url: details_adm_projekts_projekt_path(@projekt) },
      { name: t(".title") }
    ]
  end

  def report_summary
    authorize [:adm, :projekts, @projekt], :show?

    @evaluation = @projekt.projekt_evaluation

    return redirect_to(evaluation_adm_projekts_projekt_path(@projekt)) if @evaluation.blank? || !@evaluation.completed?

    @breadcrumbs = [
      { name: @projekt.page&.title || @projekt.name, url: details_adm_projekts_projekt_path(@projekt) },
      { name: t("adm.projekts.projekts.evaluation.title"), url: evaluation_adm_projekts_projekt_path(@projekt) },
      { name: t("adm.projekts.projekts.evaluation.report_summary_card.title") }
    ]
  end

  def evaluation_phase
    authorize [:adm, :projekts, @projekt], :show?

    @evaluation = @projekt.projekt_evaluation

    return redirect_to(evaluation_adm_projekts_projekt_path(@projekt)) if @evaluation.blank? || !@evaluation.completed?

    projekt_phase = @projekt.projekt_phases.find_by(id: params[:phase_id])
    return redirect_to(evaluation_adm_projekts_projekt_path(@projekt)) if projekt_phase.nil?

    load_phase_evaluation(@projekt, projekt_phase)

    return redirect_to(evaluation_adm_projekts_projekt_path(@projekt)) unless phase_row_with_data?(@phase_row)

    @back_button_url = evaluation_adm_projekts_projekt_path(@projekt)

    @breadcrumbs = [
      { name: @projekt.page&.title || @projekt.name, url: details_adm_projekts_projekt_path(@projekt) },
      { name: t("adm.projekts.projekts.evaluation.title"), url: evaluation_adm_projekts_projekt_path(@projekt) },
      { name: (@phase_row.data || {})["phase_title"] }
    ]
  end

  def poll_answer_participation
    authorize [:adm, :projekts, @projekt], :show?

    answer = poll_answer

    participation =
      if answer.present?
        PollAnswerDetailsQuery.new(answer, row: poll_answer_row(answer)).participation
      else
        {}
      end

    render partial: "adm/projekts/projekts/evaluation/poll_answer_participation_section",
           locals: { participation: participation, answer_id: params[:answer_id] },
           layout: false
  end

  def poll_answer_crossectional
    authorize [:adm, :projekts, @projekt], :show?

    answer = poll_answer

    crossectional =
      if answer.present?
        PollAnswerDetailsQuery.new(answer, row: poll_answer_row(answer)).crossectional
      else
        { answer: nil, groups: [] }
      end

    render partial: "adm/projekts/projekts/evaluation/poll_answer_crossectional_section",
           locals: { crossectional: crossectional, answer_id: params[:answer_id] },
           layout: false
  end

  def evaluation_visibility
    authorize [:adm, :projekts, @projekt], :update?

    @evaluation = @projekt.projekt_evaluation
    @projekt_phases = @projekt.projekt_phases.sorted
      .includes(:projekt_phase_evaluation_visibility)

    requested_phase_id = params[:phase_id].to_i
    requested_phase = @projekt_phases.find { |phase| phase.id == requested_phase_id }

    if requested_phase
      @projekt_phases = [requested_phase]
      @back_button_url = evaluation_phase_adm_projekts_projekt_path(@projekt, phase_id: requested_phase.id)
    else
      @back_button_url = evaluation_adm_projekts_projekt_path(@projekt)
    end

    @phase_visibilities = build_phase_visibility_map(@projekt_phases)

    @breadcrumbs = [
      { name: @projekt.page&.title || @projekt.name, url: details_adm_projekts_projekt_path(@projekt) },
      { name: t("adm.projekts.projekts.evaluation.title"), url: evaluation_adm_projekts_projekt_path(@projekt) },
      { name: t(".title") }
    ]
  end

  def update_evaluation_visibility
    authorize [:adm, :projekts, @projekt], :update?

    ProjektEvaluations::UpdateVisibilityService.call(
      projekt: @projekt,
      phase_params: phase_visibility_params
    )

    respond_to do |format|
      format.json { head :no_content }
      format.html do
        flash[:notice] = t(".success")

        # return_to is whitelisted: only the press tab, which embeds the same form
        if params[:return_to] == "press"
          redirect_to press_adm_projekts_projekt_path(@projekt, anchor: "press-publish")
        else
          redirect_to evaluation_visibility_adm_projekts_projekt_path(@projekt, phase_id: params[:phase_id].presence)
        end
      end
    end
  end

  def toggle_evaluation_section_visibility
    authorize [:adm, :projekts, @projekt], :update?

    projekt_phase = @projekt.projekt_phases.find(params[:phase_id])

    ProjektEvaluations::ToggleSectionVisibilityService.call(
      projekt_phase: projekt_phase,
      section_key: params[:section_key],
      visible: params[:visible]
    )

    render json: { tabs: footer_evaluation_tabs_shown(projekt_phase),
                   switches: footer_evaluation_tab_switches(projekt_phase) }
  end

  def toggle_evaluation_tab_visibility
    authorize [:adm, :projekts, @projekt], :update?

    projekt_phase = @projekt.projekt_phases.find(params[:phase_id])

    ProjektEvaluations::ToggleTabVisibilityService.call(
      projekt_phase: projekt_phase,
      tab: params[:tab],
      visible: params[:visible]
    )

    render json: { tabs: footer_evaluation_tab_visibility(projekt_phase),
                   switches: footer_evaluation_tab_switches(projekt_phase) }
  end

  def generate_evaluation
    authorize [:adm, :projekts, @projekt], :update?

    evaluation = @projekt.projekt_evaluation || @projekt.build_projekt_evaluation
    evaluation.update!(status: :processing)

    ProjektEvaluations::GenerateEvaluationJob.perform_later(@projekt.id)

    flash[:notice] = I18n.t("adm.projekts.projekts.generate_evaluation.started")

    redirect_to evaluation_adm_projekts_projekt_path(@projekt)
  end

  def evaluation_status
    authorize [:adm, :projekts, @projekt], :show?
    evaluation = @projekt.projekt_evaluation

    render json: {
      status: evaluation&.status || "pending",
      generated_at: evaluation&.generated_at&.iso8601
    }
  end

  def regenerate_phase_evaluation
    enqueue_phase_regeneration(ProjektEvaluations::GeneratePhaseEvaluationJob)
  end

  def regenerate_phase_regular_stats
    enqueue_phase_regeneration(ProjektEvaluations::RegeneratePhaseRegularStatsJob)
  end

  def regenerate_phase_ai_stats
    enqueue_phase_regeneration(ProjektEvaluations::RegeneratePhaseAiStatsJob, ai: true)
  end

  def phase_evaluation_status
    authorize [:adm, :projekts, @projekt], :show?
    evaluation = @projekt.projekt_evaluation
    row = evaluation&.projekt_phase_evaluations&.find_by(projekt_phase_id: params[:phase_id])

    render json: {
      status: row&.status || "pending",
      generated_at: row&.generated_at&.iso8601,
      error: row&.status == "failed"
    }
  end

  def evaluation_pdf_options
    authorize [:adm, :projekts, @projekt], :show?
    @evaluation = @projekt.projekt_evaluation

    if @evaluation.blank? || !@evaluation.completed?
      redirect_to evaluation_adm_projekts_projekt_path(@projekt)
      return
    end

    @originating_phase_id = resolve_originating_phase_id(@evaluation, params[:phase_id])
    @selection_defaults = PdfServices::EvaluationPdfSelection.defaults_for(
      evaluation: @evaluation,
      phase_id: @originating_phase_id,
      section_group: params[:section_group].presence
    )
    # Opened from a phase with its visibility set, the ticks are its public sections (see .defaults_for).
    @preselected_public = @originating_phase_id.present? &&
                          ProjektPhaseEvaluationVisibility.exists?(projekt_phase_id: @originating_phase_id)

    @back_button_url =
      if @originating_phase_id.present?
        evaluation_adm_projekts_projekt_path(@projekt, anchor: "phase-#{@originating_phase_id}")
      else
        evaluation_adm_projekts_projekt_path(@projekt)
      end

    @breadcrumbs = [
      { name: @projekt.page&.title || @projekt.name, url: details_adm_projekts_projekt_path(@projekt) },
      { name: t(".title") }
    ]
  end

  def evaluation_pdf
    authorize [:adm, :projekts, @projekt], :show?
    @evaluation = @projekt.projekt_evaluation

    if @evaluation.blank? || !@evaluation.completed?
      redirect_to evaluation_adm_projekts_projekt_path(@projekt)
      return
    end

    selection = PdfServices::EvaluationPdfSelection.from_params(@evaluation, params[:pdf_options])

    html = render_to_string(
      template: "adm/projekts/projekts/evaluation/pdf",
      layout: "pdf_evaluation",
      locals: {
        projekt: @projekt,
        evaluation: @evaluation,
        selection: selection
      }
    )

    pdf =
      begin
        Grover.new(html, display_url: request.base_url).to_pdf
      rescue Grover::JavaScript::Error => e
        Sentry.capture_exception(e, extra: { projekt_id: @projekt.id, stage: "evaluation_pdf" }) if defined?(Sentry)

        render json: { error: "renderer_unavailable" }, status: :service_unavailable
        return
      end

    send_data pdf,
      filename: "evaluation_#{@projekt.id}_#{Time.current.strftime('%Y%m%d')}.pdf",
      type: "application/pdf",
      disposition: "attachment"
  end

  def update
    authorize [:adm, :projekts, @projekt]

    if @projekt.update(projekt_params)
      flash.now[:success] = t("adm.attribute.update.success")
    end

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(
          turbo_frame_request_id,
          partial: "adm/projekts/projekts/#{frame_partial_path}",
          locals: { projekt: @projekt }
        )
      end
      format.json { render json: { projekt: @projekt.serialize } }
    end
  end

  def destroy
    authorize [:adm, :projekts, @projekt]

    @projekt.children.each { |child| child.update(parent: nil) }
    @projekt.debates.unscope(where: :hidden_at).each { |debate| debate.update(projekt_id: nil) }
    @projekt.proposals.unscope(where: :hidden_at).each { |proposal| proposal.update(projekt_id: nil) }
    @projekt.polls.unscope(where: :hidden_at).each { |poll| poll.update(projekt_id: nil) }
    @projekt.destroy!

    redirect_to adm_projekts_root_path, notice: t("adm.projekts.projekts.destroy.success")
  end

  def notify_reviewers
    authorize [:adm, :projekts, @projekt], :update?

    NotificationServices::NewProjektNotifier.call(@projekt)

    respond_to do |format|
      format.html { redirect_to page_path(@projekt.page.slug), notice: t(".success") }
      format.json { render json: { success: true, message: t(".success") } }
    end
  end

  def whatsapp
    authorize [:adm, :projekts, @projekt], :update?

    @eligible_projekt_phases = Whatsapp::EligiblePhasesQuery.call(projekt: @projekt)
    @projekt_token = ::Whatsapp::QrToken.for_projekt(@projekt)

    @breadcrumbs = [
      { name: t("adm.menu.items.projekts"), icon: "folder", url: adm_projekts_root_path },
      { name: @projekt.page&.title || @projekt.name, url: details_adm_projekts_projekt_path(@projekt) },
      { name: t(".title") }
    ]
  end

  def whatsapp_broadcast
    authorize [:adm, :projekts, @projekt], :update?

    if !::Whatsapp.broadcast_available?
      return redirect_to details_adm_projekts_projekt_path(@projekt),
        alert: t("adm.projekts.projekts.whatsapp_broadcast.not_configured")
    end

    if !@projekt.announceable_on_whatsapp?
      return redirect_to details_adm_projekts_projekt_path(@projekt),
        alert: t("adm.projekts.projekts.whatsapp_broadcast.not_published")
    end

    @projekt.reset_whatsapp_broadcast!

    ::Whatsapp::BroadcastProjektJob.perform_later(@projekt.id)

    redirect_to details_adm_projekts_projekt_path(@projekt),
      notice: t("adm.projekts.projekts.whatsapp_broadcast.enqueued",
        count: Whatsapp::Account.subscribed.count)
  end

  def toggle_hide_content_background
    authorize [:adm, :projekts, @projekt], :update?

    @projekt.update!(show_content_background: !@projekt.show_content_background)

    render json: { show_content_background: @projekt.show_content_background }
  end

  def update_color
    authorize [:adm, :projekts, @projekt], :update?

    if @projekt.update(color: params[:color].presence)
      render json: { ok: true, color: @projekt.color }
    else
      render json: { ok: false, errors: @projekt.errors.full_messages },
             status: :unprocessable_entity
    end
  end

  def update_taxonomy
    authorize [:adm, :projekts, @projekt], :update?

    if @projekt.update(taxonomy_params)
      render json: { ok: true }
    else
      render json: { ok: false, errors: @projekt.errors.full_messages },
             status: :unprocessable_entity
    end
  end

  def convert_to_new_content_block_mode
    authorize [:adm, :projekts, @projekt], :update?

    result = ::Projekts::ConvertToNewContentBlockMode.call(projekt: @projekt)

    if result.success?
      flash[:notice] = t("custom.projekts.page.convert_to_content_blocks.success")
    else
      flash[:error] = t("custom.projekts.page.convert_to_content_blocks.error")
    end

    redirect_to page_path(@projekt.page.slug)
  end

  def toggle_activated
    authorize [:adm, :projekts, @projekt], :update?

    @projekt.update!(activated: ActiveModel::Type::Boolean.new.cast(params[:projekt][:activated]))
  end

  def update_default_phase
    authorize [:adm, :projekts, @projekt], :update?

    @projekt_phase = @projekt.projekt_phases.find(params[:projekt_phase_id])
    param_key = @projekt_phase.model_name.param_key
    phase_params = params[param_key] || params[:projekt_phase]
    @projekt_phase.default_phase = phase_params[:default_phase]
    @projekt_phases = @projekt.projekt_phases

    respond_to do |format|
      format.turbo_stream
      format.json { head :ok }
    end
  rescue ActiveRecord::RecordInvalid => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def update_image
    authorize [:adm, :projekts, @projekt], :update?

    page = @projekt.page
    image = page.image || ::Image.new(imageable: page)
    image.accepted_content_types_override = AdminImage::ALLOWED_CONTENT_TYPES
    image.max_file_size_override = PROJEKT_IMAGE_MAX_FILE_SIZE_MB
    image.attachment = params.require(:file)
    image.user = current_user

    if image.save
      page.association(:image).reset

      render json: { ok: true, message: t(".success") }
    else
      render json: { ok: false, errors: image.errors.full_messages },
             status: :unprocessable_entity
    end
  end

  # The banner is uploaded straight to update_image with no form around it, so
  # declaring an externally generated picture needs its own write path.
  def update_image_ai_generated
    authorize [:adm, :projekts, @projekt], :update?

    image = @projekt.page&.image

    if image.blank?
      render json: { ok: false }, status: :unprocessable_entity
      return
    end

    image.ai_generated = ActiveModel::Type::Boolean.new.cast(params[:ai_generated]) == true

    if image.save
      render json: { ok: true, ai_generated: image.ai_generated }
    else
      render json: { ok: false, errors: image.errors.full_messages },
             status: :unprocessable_entity
    end
  end

  def update_image_credits
    authorize [:adm, :projekts, @projekt], :update?

    image = @projekt.page&.image

    if image.blank?
      render json: { ok: false }, status: :unprocessable_entity
      return
    end

    image.credits = params[:credits].to_s.strip.presence

    if image.save
      render json: { ok: true, credits: image.credits, credit_html: helpers.image_credit_html(image) }
    else
      render json: { ok: false, errors: image.errors.full_messages },
             status: :unprocessable_entity
    end
  end

  def delete_image
    authorize [:adm, :projekts, @projekt], :update?

    @projekt.page.image&.destroy
    @projekt.page.association(:image).reset

    render json: { ok: true, message: t(".success") }
  end

  def generate_image
    authorize [:adm, :projekts, @projekt], :update?

    if !Ai::Settings.ai_available?
      render json: { ok: false }, status: :forbidden
      return
    end

    use_projekt_content = ActiveModel::Type::Boolean.new.cast(params[:use_projekt_content]) == true

    @projekt.update_column(:banner_image_generation_status, "processing")
    ::Projekts::GenerateBannerImageJob.perform_later(
      @projekt.id,
      current_user.id,
      params[:prompt].to_s,
      use_projekt_content
    )

    render json: { status: "processing" }
  end

  def generate_image_status
    authorize [:adm, :projekts, @projekt], :show?

    status = @projekt.banner_image_generation_status || "pending"
    payload = { status: status }

    if status == "completed"
      payload[:image_url] = generated_banner_image_url
    end

    render json: payload
  end

  private

    def footer_evaluation_tab_visibility(projekt_phase)
      {
        poll_stats: projekt_phase.evaluation_tab_publicly_visible?("poll_stats"),
        stats: projekt_phase.evaluation_tab_publicly_visible?("stats"),
        ai: projekt_phase.evaluation_tab_publicly_visible?("ai")
      }
    end

    # As the projekt page decides it. Polls have pages of their own, which also
    # go by the settings of the phase while there is no evaluation.
    def footer_evaluation_tabs_shown(projekt_phase)
      if projekt_phase.is_a?(::ProjektPhase::VotingPhase)
        return footer_evaluation_tab_visibility(projekt_phase)
      end

      %w[poll_stats stats ai].index_with do |tab|
        helpers.footer_evaluation_tab_public_visible?(projekt_phase, tab)
      end
    end

    # Where the switches of the tabs stand: the themes have their own.
    def footer_evaluation_tab_switches(projekt_phase)
      %w[poll_stats stats ai].index_with { projekt_phase.analysis_tab_publicly_visible?(it) }
    end

    # Without AI, a Mitmachbox phase's AI regeneration is refused before the
    # row changes, or the row would stay on "processing".
    def enqueue_phase_regeneration(job_class, ai: false)
      authorize [:adm, :projekts, @projekt], :update?

      projekt_phase = @projekt.projekt_phases.find(params[:phase_id])

      if ai && projekt_phase.is_a?(ProjektPhase::MitmachboxPhase) && !Ai::Settings.ai_available?
        return render json: { error: "ai_not_available" }, status: :unprocessable_entity
      end

      evaluation = @projekt.projekt_evaluation || @projekt.create_projekt_evaluation!(status: :pending)

      row = evaluation.projekt_phase_evaluations.find_or_initialize_by(projekt_phase_id: projekt_phase.id)
      row.update!(status: :processing)

      job_class.perform_later(row.id)

      render json: {
        status: row.status,
        projekt_phase_evaluation_id: row.id
      }
    end

    def find_projekt
      @projekt = Projekt.find(params[:id])
    end

    # Where the poller sends the admin once the copy ends, succeeded or not --
    # a plain reload cannot carry a message.
    def finished_copy_url
      return nil if @projekt.copy_in_progress?

      adm_projekts_root_path(finished_copy: @projekt.id)
    end

    def poll_answer
      Poll::Question::Answer
        .eager_load(question: { poll: :projekt_phase })
        .where(projekt_phases: { projekt_id: @projekt.id })
        .find_by(id: params[:answer_id])
    end

    def poll_answer_row(answer)
      answer.question.rows.find_by(id: params[:row_id]) if params[:row_id].present?
    end

    def generated_banner_image_url
      attachment = @projekt.page&.image&.attachment
      return nil if attachment.blank?

      Rails.application.routes.url_helpers.rails_blob_url(attachment, only_path: true)
    end

    def images_query_params
      params.permit(
        :search, :extension, :size_min_mb, :size_max_mb,
        :created_from, :created_to, :updated_from, :updated_to,
        :sort
      ).merge(type: "picture", projekt_id: @projekt.id)
    end

    def documents_query_params
      params.permit(
        :search, :extension, :size_min_mb, :size_max_mb,
        :created_from, :created_to, :updated_from, :updated_to,
        :sort
      ).merge(documentable_type: "Projekt", documentable_id: @projekt.id)
    end

    def set_back_button_url
      @back_button_url = adm_projekts_root_path
    end

    def resolve_originating_phase_id(evaluation, raw_phase_id)
      return nil if raw_phase_id.blank?

      candidate = raw_phase_id.to_i
      match = evaluation.phases_data.find { |p| p["phase_id"].to_i == candidate }
      match ? candidate : nil
    end

    def build_phase_visibility_map(phases)
      defaults = ProjektPhaseEvaluationVisibility::SECTION_COLUMNS
        .each_with_object({}) { |col, memo| memo[col] = false }

      phases.each_with_object({}) do |phase, memo|
        memo[phase.id] = phase.projekt_phase_evaluation_visibility ||
          phase.build_projekt_phase_evaluation_visibility(defaults)
      end
    end

    def phase_visibility_params
      return {} if params[:projekt_phase_evaluation_visibilities].blank?

      params.require(:projekt_phase_evaluation_visibilities).permit!.to_h
    end

    def projekt_params
      params.require(:projekt).permit(
        :name, :total_duration_start, :total_duration_end,
        :show_start_date_in_frontend, :show_end_date_in_frontend,
        :geozone_affiliated,
        :landing_page_id,
        :parent_id,
        :tag_list,
        geozone_affiliation_ids: [],
        registered_address_district_affiliation_ids: [],
        individual_group_value_ids: [],
        sdg_goal_ids: []
      )
    end

    def process_tags
      return if params[:projekt].blank?
      return if params[:projekt][:tag_list_predefined].nil?

      params[:projekt][:tag_list] = params[:projekt][:tag_list_predefined]
      params[:projekt].delete(:tag_list_predefined)
    end

    def create_params
      params.require(:projekt).permit(:name)
    end

    # Inline sidebar editors (SDG goals + category tags) on the projekt page.
    # The category selector submits its value in :tag_list_predefined, which
    # maps onto the taggable :tag_list attribute.
    def taxonomy_params
      if params[:projekt].key?(:tag_list_predefined)
        params[:projekt][:tag_list] = params[:projekt].delete(:tag_list_predefined)
      end

      params.require(:projekt).permit(:tag_list, sdg_goal_ids: [])
    end

    def build_dt_import_url
      Dt.file_import_url(user_id: current_user.id)
    end
end

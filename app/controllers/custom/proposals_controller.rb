load Rails.root.join("app", "controllers", "proposals_controller.rb")

class ProposalsController
  include ProposalsHelper
  include ProjektControllerHelper
  include Takeable
  include RandomSeed
  include GuestUsers
  include CustomHelper
  include LandingPageResolvable
  include HiddenSDGFilters
  include OnBehalfOfAccountLinking
  include SimilarContributionsCheck
  include PhaseSubmissionGuard
  include SavedDrafts

  MAP_PINS_LAZY_LOAD_THRESHOLD = 50

  # A page shows 24 cards; the cap only stops a hand-rolled request from asking us to re-render
  # every proposal in the phase.
  MAX_REFRESHED_CARDS = 50

  before_action :set_projekts_for_selector, only: [:new, :edit, :create, :update]
  before_action :set_random_seed, only: :index
  prepend_before_action :load_draft_proposal_for_admin, only: :show

  skip_load_and_authorize_resource only: [:similar_contributions_status, :publish_draft, *SavedDrafts::ACTIONS]
  skip_authorization_check only: [:similar_contributions_status, :publish_draft, *SavedDrafts::ACTIONS]
  before_action :load_own_similarity_draft, only: [:similar_contributions_status, :publish_draft]

  def index_customization
    resolve_landing_page_from_slug

    if params[:order].nil?
      @current_order = Setting["selectable_setting.proposals.default_order"]
    end
    @resource_name = "proposal"

    @geozones = Geozone.all
    @districts = RegisteredAddress::District.all.sort_by(&:name_for_display)
    @selected_geozone_affiliation = params[:geozone_affiliation] || "all_resources"
    @affiliated_districts = (params[:affiliated_districts] || "").split(",").map(&:to_i)
    @affiliated_geozones = (params[:affiliated_geozones] || "").split(",").map(&:to_i)
    @selected_geozone_restriction = params[:geozone_restriction] || "no_restriction"
    @restricted_geozones = (params[:restricted_geozones] || "").split(",").map(&:to_i)

    discard_draft
    discard_archived
    load_retired
    load_selected
    load_featured
    remove_archived_from_order_links

    @scoped_projekt_ids = Proposal.scoped_projekt_ids_for_index(helpers.listing_user)

    if @landing_page.present?
      @scoped_projekt_ids = @scoped_projekt_ids & landing_page_scoped_projekt_ids
    end
    @top_level_active_projekts = Projekt.top_level.current.where(id: @scoped_projekt_ids)
    @top_level_archived_projekts = Projekt.top_level.expired.where(id: @scoped_projekt_ids)

    related_projekt_ids = @resources.joins(:projekt_phase).pluck("projekt_phases.projekt_id").uniq
    related_projekts = Projekt.where(id: related_projekt_ids)
    @categories = Tag.category.joins(:taggings)
      .where(taggings: { taggable_type: "Projekt", taggable_id: related_projekt_ids }).order(:name).uniq
    if params[:sdg_goals].present?
      sdg_goal_ids = SDG::Goal.where(code: params[:sdg_goals].split(",")).ids
      @sdg_targets = SDG::Target.where(goal_id: sdg_goal_ids).joins(:relations)
        .where(sdg_relations: { relatable_type: "Projekt", relatable_id: related_projekt_ids })
    end

    @resources =
      @resources
        .where(admin_accepted: true)
        .meets_minimum_supports
        .by_projekt_id(@scoped_projekt_ids)

    @all_resources = @resources

    # Search term and filters narrow together.
    take_by_my_posts
    take_by_geozone_affiliations
    take_by_geozone_restrictions
    take_by_projekts(@scoped_projekt_ids)

    if request.format.json?
      render json: JSON.generate(
        MapLocation.flatten_feature_collections(
          all_proposal_map_locations(@resources)
        )
      )

      return
    end

    @proposals_map_pin_count =
      proposal_map_pin_count_up_to(@resources, MAP_PINS_LAZY_LOAD_THRESHOLD)

    @proposals_coordinates =
      if @proposals_map_pin_count <= MAP_PINS_LAZY_LOAD_THRESHOLD
        all_proposal_map_locations(@resources)
      else
        []
      end

    @proposals = @resources.perform_sort_by(@current_order, session[:random_seed]).page(params[:page]).per(24).with_index_card_associations

    respond_to do |format|
      format.html do
        if Setting.new_design_enabled?
          render :index_new
        else
          render :index
        end
      end

      format.csv do
        redirect_to proposals_path and return unless current_user&.administrator?

        send_data CsvServices::ProposalsExporter.call(@resources.limit(nil)),
          filename: "proposals-#{Time.current.strftime("%d-%m-%Y-%H-%M-%S")}.csv"
      end
    end
  end

  def new
    @projekt_phase = ProjektPhase::ProposalPhase.find_by(id: params[:projekt_phase_id])

    if @projekt_phase.blank?
      redirect_to proposals_path
    elsif !@projekt_phase.selectable_by?(current_user)
      redirect_to page_path(@projekt_phase.projekt.page.slug,
                            projekt_phase_id: @projekt_phase.id,
                            anchor: "filter-subnav")
    end

    @resource = resource_model.new(projekt_phase: @projekt_phase)
    set_geozone
    set_resource_instance
    @selected_projekt = Projekt.find(params[:projekt_id]) if params[:projekt_id]

    if @projekt_phase.present?
      resolve_landing_page_for_projekt(@projekt_phase.projekt)
    end
  end

  def edit
    prepare_edit_form
  end

  def update
    refused_phase = refused_phase_change(resource, proposal_params[:projekt_phase_id])
    return respond_with_refused_submission(refused_phase) if refused_phase

    if resource.update(proposal_params)
      NotificationServices::NewProposalNotifier.new(resource.id).call if resource.published?
      redirect_to resource, notice: t("custom.user_resources.sheet.edit.saved")
    else
      prepare_edit_form
      render :edit
    end
  end

  def create
    @proposal = Proposal.new(proposal_params.merge(author: current_user))
    @projekt_phase = @proposal.projekt_phase
    return respond_with_refused_submission(@projekt_phase) if submission_refused?(@projekt_phase)

    @proposal.admin_accepted = false if @projekt_phase.feature?("general.require_admin_acceptance")

    return create_draft(@proposal) if save_as_draft_requested?

    if @proposal.invalid? || !link_on_behalf_of_account(@proposal)
      return respond_with_invalid_proposal
    end

    if similar_contributions_check_requested?(@projekt_phase)
      return respond_with_invalid_proposal if !start_similar_contributions_check(@proposal)

      return respond_with_started_check
    end

    return respond_with_invalid_proposal if !@proposal.save

    if params[:save_draft].present?
      redirect_to proposal_path(@proposal),
        notice: I18n.t("flash.actions.create.proposal")

    else
      publish_checked_proposal

      respond_with_published_proposal
    end
  end

  def suggest
    super

    @resources = @resources&.admin_accepted
  end

  def similar_contributions_status
    render json: similar_contributions_status_payload(@proposal)
  end

  def publish_draft
    if submission_refused?(@proposal.projekt_phase)
      return respond_with_refused_submission(@proposal.projekt_phase)
    end

    if ai_drafted?(@proposal)
      return redirect_to_ai_flow(generate_proposal_edit_draft_path(@proposal))
    end

    if unchecked_saved_draft?(@proposal)
      return redirect_to_ai_flow(edit_draft_proposal_path(@proposal))
    end

    publish_checked_proposal

    respond_with_published_proposal
  end

  def publish
    Proposals::HoldForModerationService.call(@proposal)
    @proposal.publish

    if @proposal.projekt_phase.active?
      redirect_to page_path(
        @proposal.projekt_phase.projekt.page.slug,
        anchor: "filter-subnav",
        projekt_phase_id: @proposal.projekt_phase.id,
        order: "created_at"), notice: t("proposals.notice.published")
    else
      redirect_to proposals_path(order: "created_at"), notice: t("proposals.notice.published")
    end
  end

  def show
    super
    @projekt = @proposal.projekt_phase&.projekt
    auto_sign_in_guest_for(@proposal.projekt_phase)

    if @projekt.nil?
      redirect_to proposals_path

      return
    end

    if !@proposal.admin_accepted? && !allowed_to_preview_pending?
      redirect_to proposals_path, notice: t("proposals.notice.not_public_yet") and return
    end

    # @notifications = @proposal.notifications
    @notifications = @proposal.notifications.not_moderated
    @milestones = @proposal.milestones

    @related_contents = Kaminari.paginate_array(@proposal.relationed_contents)
                                .page(params[:page]).per(5)

    @affiliated_districts = (params[:affiliated_districts] || "").split(",").map(&:to_i)
    @restricted_geozones = (params[:restricted_geozones] || "").split(",").map(&:to_i)

    resolve_landing_page_for_projekt(@projekt)

    if request.path != proposal_path(@proposal)
      redirect_to proposal_path(@proposal), status: :moved_permanently

    elsif !@projekt.visible_for?(current_user)
      @individual_group_value_names = @projekt.individual_group_values.map(&:name)
      render "custom/pages/forbidden"

    elsif Setting.new_design_enabled?
      @proposal.description = process_oembeds(@proposal.description)
      render :show_new

    else
      render :show
    end
  end

  def vote
    if up_and_down_voting_enabled?
      @voted = @proposal.register_vote(voting_user, params[:value])
    else
      @follow = Follow.find_or_create_by!(user: voting_user, followable: @proposal)
      @voted = @proposal.register_vote(voting_user, "yes")
    end

    prepare_cards_to_refresh
  end

  def unvote
    @follow = Follow.find_by(user: voting_user, followable: @proposal)

    @follow.destroy! if @follow

    @voted = !@proposal.unvote_by(voting_user)

    prepare_cards_to_refresh
  end

  def flag
    flag = Flag.flag(current_user, @proposal)
    Flags::NotifyModerationJob.perform_later(flag.id) if flag
    @proposal.update!(ignored_flag_at: nil)

    refresh_flag_actions
  end

  def unflag
    Flag.unflag(current_user, @proposal)
    refresh_flag_actions
  end

  private

    # A link sends the visitor back to the page. A button of the redesign asks by script
    # and gets its block swapped, so the page stays where it is.
    def refresh_flag_actions
      respond_to do |format|
        format.html { redirect_to @proposal }
        format.js { render "shared/_refresh_flag_actions", locals: { flaggable: @proposal } }
      end
    end

    # A proposal awaiting moderation is hidden from the portal, but not from the
    # person who wrote it: they are the one party who already knows it exists and
    # has the most reason to check what was submitted. This is the only way a
    # WhatsApp submitter can see their own pending proposal at all — the chat
    # sends them the link, and it stops being a dead end once they are logged in.
    #
    # Acceptance is gated here rather than in CanCan, so the signed link from an
    # on-behalf-of account mail has to be admitted here too — otherwise that mail
    # sends its recipient to a page that turns them away. :preview rather than
    # :show because every proposal is :read-able to everyone, so only an action
    # nothing else grants can single out the record that link names.
    def allowed_to_preview_pending?
      return true if can?(:preview, @proposal)

      !@proposal.pending_acceptance_hidden_from?(current_user)
    end

    # The support and withdraw buttons carry the ids of the cards that were on screen, so the
    # response can refresh all of them. Only the clicked card is re-rendered otherwise, and
    # crossing the phase's supports limit changes what every other card in the phase shows.
    #
    # Mirrors Budgets::Ballot::LinesController#load_investments, which solves the same
    # interdependency for ballot lines. Scoped to the phase the vote happened in, both because
    # that is the only phase whose cards can have changed and because it keeps a caller from
    # asking for arbitrary proposals. Phases without a supports limit keep re-rendering a single
    # card, as they did before the limit existed.
    #
    # Runs after the vote is written, never as a before_action: the answers being re-rendered
    # depend on it. All the cards reach the same ProjektPhase instance, so resetting its cache
    # once is enough for the whole response.
    def prepare_cards_to_refresh
      projekt_phase = @proposal.projekt_phase
      projekt_phase&.reset_permission_problem_cache!

      # The card sends this back so the re-render keeps the share popup it had. Only list cards
      # carry one; the show page renders the same component without it.
      @show_share_popup = params[:show_share_popup] == "true"
      # The detail page sends this back so its support area keeps the wide button.
      @counter = params[:counter] == "true"

      return if params[:proposals_ids].blank?
      return unless projekt_phase&.supports_limit_applies?

      @proposal_ids = Array(params[:proposals_ids]).first(MAX_REFRESHED_CARDS)
      @proposals = projekt_phase.proposals
                                .where(id: @proposal_ids)
                                .where.not(id: @proposal.id)
                                .includes(:votes_for)
    end

    def load_draft_proposal_for_admin
      return if current_user.blank?
      return if !current_user.administrator?

      proposal = Proposal.unscoped.find_by(id: params[:id])

      if proposal&.draft && !proposal.saved_draft?
        @proposal = proposal
      end
    end

    def proposal_params
      attributes = [:id, :video_url, :responsible_name, :tag_list, :on_behalf_of,
                    :on_behalf_of_company_name, :on_behalf_of_email,
                    :geozone_id, :projekt_id, :projekt_phase_id, :related_sdg_list,
                    :terms_of_service, :terms_data_storage, :terms_data_protection, :terms_general, :resource_terms,
                    :sentiment_id,
                    projekt_label_ids: [],
                    image_attributes:,
                    cover_video_attributes: [:id, :cached_attachment, :user_id, :_destroy],
                    documents_attributes: [:id, :title, :attachment, :cached_attachment,
                                           :user_id, :_destroy],
                    map_location_attributes:]
      translations_attributes = translation_params(Proposal, except: :retired_explanation)
      params.require(:proposal).permit(attributes, translations_attributes)
    end

    # The draft default scope hides unpublished contributions, so the citizen's
    # own in-flight draft has to be looked up past it.
    def load_own_similarity_draft
      @proposal = Proposal
        .unscope(where: :draft)
        .where(author: current_user)
        .find(params[:id])
      @projekt_phase = @proposal.projekt_phase
    end

    def saved_draft
      @proposal
    end

    def find_saved_draft
      @proposal = Proposal.saved_drafts.where(author: current_user).find(params[:id])
      @projekt_phase = @proposal.projekt_phase
    end

    # A draft stays in the phase it was started in.
    def saved_draft_params
      proposal_params.except(:id, :projekt_id, :projekt_phase_id)
    end

    def publish_checked_proposal
      UserResources::PublishService.call(@proposal)
    end

    def respond_with_invalid_proposal
      respond_to do |format|
        format.html { render_new_form }
        format.json do
          render json: similar_contributions_invalid_payload(@proposal),
                 status: :unprocessable_entity
        end
      end
    end

    def respond_with_started_check
      respond_to do |format|
        format.html { render_new_form }
        format.json do
          render json: similar_contributions_check_started_payload(
            @proposal,
            publish_url: publish_draft_proposal_path(@proposal)
          )
        end
      end
    end

    def respond_with_published_proposal
      respond_to do |format|
        format.html do
          redirect_to proposal_path(@proposal), notice: t("proposals.notice.published")
        end

        format.json do
          flash[:notice] = t("proposals.notice.published")

          render json: { status: "published", redirect_url: proposal_path(@proposal) }
        end
      end
    end

    alias_method :publish_checked_resource, :publish_checked_proposal
    alias_method :respond_with_invalid_resource, :respond_with_invalid_proposal
    alias_method :respond_with_published_resource, :respond_with_published_proposal

    # What the edit page needs around its form, also when it comes back with errors:
    # the project of the entry and the colours of its landing page.
    def prepare_edit_form
      @selected_projekt = @proposal&.projekt_phase&.projekt

      params[:projekt_phase_id] = @proposal&.projekt_phase&.id
      params[:projekt_id] = @selected_projekt&.id

      if @selected_projekt.present?
        resolve_landing_page_for_projekt(@selected_projekt)
      end
    end

    def render_new_form
      params[:projekt_phase_id] = @proposal&.projekt_phase&.id
      params[:projekt_id] = @proposal&.projekt_phase&.projekt&.id

      if @projekt_phase.present?
        resolve_landing_page_for_projekt(@projekt_phase.projekt)
      end

      render(@proposal&.persisted? && @proposal.saved_draft? ? :edit_draft : :new)
    end

    def voting_user
      return current_user unless params[:offline_user_id].present?

      current_user.officing_manager? ? User.find(params[:offline_user_id]) : current_user
    end

    def up_and_down_voting_enabled?
      @proposal.projekt_phase.feature?("resource.enable_up_and_down_voting")
    end
end

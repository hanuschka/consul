load Rails.root.join("app", "controllers", "pages_controller.rb")

class PagesController < ApplicationController
  include CommentableActions
  include HasOrders
  include CustomHelper
  include ProposalsHelper
  include Takeable
  include RandomSeed
  include HasEmbeddableShortcodes
  include GuestUsers
  include LandingPageResolvable
  include ProjektPreviewable

  helper DeficiencyReportsHelper

  has_orders %w[most_voted newest oldest], only: :show

  before_action :set_random_seed

  FOOTER_EVALUATION_SECTION_TABS = {
    "evaluation" => "stats",
    "ai_evaluation" => "ai",
    "poll_stats" => "poll_stats"
  }.freeze

  def show
    @custom_page = SiteCustomization::Page.find_by(slug: params[:id])

    if @custom_page.present? && !@custom_page.published? && !draft_page_previewable?(@custom_page)
      @custom_page = nil
    end

    if @custom_page&.landing?
      @content_cards =
        SiteCustomization::ContentCard
          .for_landing_page(@custom_page.id)
          .active
          .to_a
    end

    set_resource_instance
    custom_page_name = Setting.new_design_enabled? ? :custom_page_new : :custom_page

    remember_projekt_preview(@custom_page&.projekt)

    @custom_page_page_visible =
      projekt_previewable?(@custom_page&.projekt) ||
      @custom_page&.projekt&.visible_for?(current_user)

    if @custom_page&.landing?
      set_landing_page_topbar_ui_variables(@custom_page)
    end

    if current_user.present?
      @namespace =
        if current_user.administrator?
          :admin
        elsif @custom_page.present? && current_user.projekt_manager?(@custom_page.projekt)
          :projekt_management
        end
    end

    if @custom_page.present? && @custom_page.projekt.present? && @custom_page_page_visible
      @projekt = @custom_page.projekt

      resolve_landing_page_for_projekt(@projekt)

      if current_user.present?
        @projekt_subscription = ProjektSubscription.find_or_initialize_by(projekt: @projekt, user: current_user)
      end

      if @projekt.projekt_phases.active.frontend_visible.any? || helpers.show_admin_controls_for_projekt?(@projekt)
        @default_projekt_phase = get_default_projekt_phase(params[:projekt_phase_id])

        if @default_projekt_phase.present?
          @projekt_phase = @default_projekt_phase

          params[:projekt_phase_id] = @default_projekt_phase.id
          params[:projekt_id] ||= @projekt.id
          remember_list
          reset_unavailable_footer_section
          auto_sign_in_guest_for(@projekt_phase)
          send("set_#{@default_projekt_phase.name}_footer_tab_variables")
        end
      end

      @cards = @custom_page.cards

      @custom_page.content = process_shortcodes(@custom_page.content, projekt: @projekt)

      if Setting["extended_feature.gdpr.two_click_iframe_solution"].present? &&
          @custom_page.content&.include?("</iframe>")
        @custom_page.content = process_iframe_embeds(@custom_page.content)
      end

      @custom_page.content = process_oembeds(@custom_page.content)

      render action: custom_page_name

    elsif @custom_page.present? && @custom_page.projekt.present?
      @individual_group_value_names = @custom_page.projekt.individual_group_values.map(&:name)
      render "custom/pages/forbidden"

    elsif @custom_page.present?
      @cards = @custom_page.cards
      @accessibility_report = AccessibilityReport.new if @custom_page.footer_key == "accessibility_report"
      if @custom_page.footer_key == "accessibility"
        @accessibility_report_page = SiteCustomization::Page.find_by(footer_key: "accessibility_report", status: "published")
      end
      render action: custom_page_name

    else
      render_not_found
    end
  rescue ActionView::MissingTemplate
    render_not_found
  end

  def projekt_phase_footer_tab
    unless request.xhr? || request.format.csv?
      return redirect_to helpers.url_to_footer_tab(extras: { anchor: "projekt-footer" }) if request.format.html?

      return head :not_acceptable
    end

    @projekt_phase = ProjektPhase.find(params[:projekt_phase_id])
    @projekt = @projekt_phase.projekt

    head :not_found and return unless footer_tab_visible?

    params[:projekt_phase_id] = @projekt_phase.id
    params[:projekt_id] ||= @projekt.id
    remember_list unless request.format.csv?
    reset_unavailable_footer_section
    auto_sign_in_guest_for(@projekt_phase)

    send("set_#{@projekt_phase.name}_footer_tab_variables")

    respond_to do |format|
      format.js { render "pages/projekt_footer/footer_tab" }
      format.csv do
        unless current_user&.has_pm_permission_to?(:manage, @projekt)
          redirect_path = page_path(@projekt.page.slug, projekt_phase_id: @projekt_phase.id, anchor: "projekt-footer")
          redirect_to redirect_path and return
        end

        if @projekt_phase.name == "debate_phase"
          send_data CsvServices::DebatesExporter.call(@resources.limit(nil)),
            filename: "debates-#{Time.current.strftime("%d-%m-%Y-%H-%M-%S")}.csv"
        elsif @projekt_phase.name == "proposal_phase"
          send_data CsvServices::ProposalsExporter.call(@resources.limit(nil)),
            filename: "proposals-#{Time.current.strftime("%d-%m-%Y-%H-%M-%S")}.csv"
        elsif @projekt_phase.name == "budget_phase"
          send_data CsvServices::BudgetInvestmentsExporter.call(@investments.limit(nil), request.base_url),
            filename: "budget_investments-#{Time.current.strftime("%d-%m-%Y-%H-%M-%S")}.csv"
        end
      end
    end
  end

  private

    LIST_CHOICES = %w[page filter order search section sentiment_id my_posts_filter
                      projekt_label_ids category_ids].freeze
    private_constant :LIST_CHOICES

    # What the visitor chose in the list of the phase, for the way back from an entry
    # (CustomNewHelper#resources_back_link). Only a choice is kept: the session is a cookie.
    def remember_list
      if request.query_parameters.slice(*LIST_CHOICES).values.any?(&:present?)
        list_path = helpers.url_to_footer_tab(extras: { anchor: "filter-subnav" })
        session[:list_path] = SessionUrlTruncator.truncate(list_path)
      else
        session.delete(:list_path)
      end
    end

    # An address without a page: for a person the error page of the platform, as for any other
    # missing page (ErrorsController), for a picture or file the status alone.
    def render_not_found
      self.response_body = nil
      return head :not_found unless request.format.html? || request.format == Mime::ALL

      @status_code = 404
      render "errors/show", status: :not_found, formats: [:html]
    end

    def set_comment_phase_footer_tab_variables
      @valid_orders = %w[most_voted newest oldest]
      @current_order = @valid_orders.include?(params[:order]) ? params[:order] : @valid_orders.first

      @commentable = @projekt_phase

      if params[:section].in?(["key_metrics", "analysis", "evaluation", "ai_evaluation"]) && can?(:read_stats, @projekt_phase) && can_view_stats_section?(params[:section], @projekt_phase)
        @stats = @projekt_phase
      else
        @comment_tree = CommentTree.new(@commentable, params[:page], @current_order)
        set_comment_flags(@comment_tree.comments)
      end
    end

    def set_debate_phase_footer_tab_variables
      @valid_orders = Debate.debates_orders(current_user)
      @valid_orders.delete("relevance")
      @current_order = if @valid_orders.include?(params[:order])
                         params[:order]
                       elsif helpers.projekt_feature?(@projekt,
  "general.set_default_sorting_to_newest") && @valid_orders.include?("created_at")
                         @current_order = "created_at"
                       else
                         Setting["selectable_setting.debates.default_order"]
                       end

      @resources = @projekt_phase.debates.for_public_render

      # Search term and filters narrow together.
      @resources = @resources.search(params[:search]) if params[:search].present?
      take_by_projekt_labels
      take_by_sentiment

      @debates = @resources.perform_sort_by(@current_order, session[:random_seed]).page(params[:page]).per(24)
    end

    def set_proposal_phase_footer_tab_variables
      @valid_orders = Proposal.proposals_orders(current_user)
      @valid_orders.delete("archival_date")
      @valid_orders.delete("relevance")
      sort_option = @projekt_phase.setting("selectable_setting.general.default_order")

      @current_order = if @valid_orders.include?(params[:order])
                         params[:order]
                       elsif sort_option.present? && @valid_orders.include?(sort_option.value)
                         sort_option.value
                       else
                         Setting["selectable_setting.proposals.default_order"]
                       end

      min_supports = @projekt_phase.settings
                                   .find_by(key: "option.resource.minimum_supports_to_show")
                                   &.value.to_i

      @resources = @projekt_phase.proposals
                                 .base_selection
                                 .with_min_supports(min_supports)

      if params[:section].in?(["key_metrics", "analysis", "evaluation", "ai_evaluation"]) && can?(:read_stats, @projekt_phase) && can_view_stats_section?(params[:section], @projekt_phase)
        @stats = @projekt_phase
      else
        # Search term and filters narrow together.
        @resources = @resources.search(params[:search]) if params[:search].present?
        take_by_projekt_labels
        take_by_sentiment
        take_by_my_posts

        @proposals_map_pin_count =
          proposal_map_pin_count_up_to(@resources, Shared::MapComponent::LAZY_LOAD_THRESHOLD,
                                       @projekt_phase)

        if @proposals_map_pin_count <= Shared::MapComponent::LAZY_LOAD_THRESHOLD
          @proposals_coordinates = all_proposal_map_locations(@resources)
          @proposals_coordinates += MasterportalPin.standalone_features_for_phase(@projekt_phase)
        else
          @proposals_coordinates = []
        end

        @proposals =
          @resources
            .perform_sort_by(@current_order, session[:random_seed])
            .page(params[:page])
            .includes([:image, :projekt_labels, :translations, :community, author: [:image, :organization], sentiment: [:translations], projekt_phase: [:settings, :projekt_labels, :geozone_restrictions, { projekt: [:translations, { page: :translations }] }]])

        if helpers.browse_mode_in_projekt_footer_tab?(@projekt_phase)
          @proposals = @proposals.page(params[:resource_browse_mode_page]).per(1)
          @proposal = @proposals.first

          if @proposal.present?
            @comment_tree = CommentTree.new(@proposal, params[:page], "newest")
            set_comment_flags(@comment_tree.comments)
          end
        else
          @proposals = @proposals.per(24)
        end
      end
    end

    def set_voting_phase_footer_tab_variables
      # @valid_filters = %w[all current]
      # @current_filter = @valid_filters.include?(params[:filter]) ? params[:filter] : @valid_filters.first

      @valid_orders = nil

      if !params[:section].in?(%w[evaluation ai_evaluation poll_stats])
        # @resources = @projekt_phase.polls.for_public_render.send(@current_filter)
        @resources = @projekt_phase.polls.for_public_render.all
        @polls = Kaminari.paginate_array(@resources.sort_for_list).page(params[:page])
      end

      set_voting_phase_evaluation_variables
    end

    def set_voting_phase_evaluation_variables
      if params[:section] == "poll_stats" &&
          helpers.footer_evaluation_tab_available?(@projekt_phase, "poll_stats")
        @poll_stats_entries = @projekt_phase.polls.for_public_render.order(id: :desc).map do |poll|
          { poll: poll, stats: Poll::Stats.new(poll) }
        end
      end

      if params[:section] == "evaluation" &&
          helpers.footer_render_frozen_evaluation?(@projekt_phase)
        @live_phase_stats = voting_phase_live_stats

        phase_polls = @projekt_phase.polls.for_public_render.limit(2).to_a
        @frontend_answer_poll = phase_polls.first if phase_polls.one?
      end
    end

    def voting_phase_live_stats
      if helpers.footer_admin_or_projekt_manager?
        cached_voting_phase_live_stats(
          "footer_live_phase_stats/admin/#{@projekt_phase.id}",
          ProjektPhaseSettingsHelper::FOOTER_LIVE_STATS_ADMIN_TTL
        )
      else
        cached_voting_phase_live_stats(
          "footer_live_phase_stats/#{@projekt_phase.id}",
          ProjektPhaseSettingsHelper::FOOTER_LIVE_STATS_TTL
        )
      end
    end

    def cached_voting_phase_live_stats(cache_key, ttl)
      cached_stats = Rails.cache.read(cache_key)
      return cached_stats if cached_stats.present?

      stats = compute_voting_phase_live_stats

      if stats.present?
        Rails.cache.write(cache_key, stats, expires_in: ttl)
      end

      stats
    end

    def compute_voting_phase_live_stats
      ProjektEvaluations::AggregateStatistics
        .new(@projekt)
        .call_for_phase(@projekt_phase)
        &.dig(:stats)
        &.deep_stringify_keys
    end

    def set_legislation_phase_footer_tab_variables
      @legislation_phase = @projekt_phase
      @current_section = params[:section] || "text"

      @process = @projekt_phase.legislation_process
      @draft_versions_list = @process&.draft_versions&.published

      if params[:text_draft_version_id]
        @draft_version = @draft_versions_list.find(params[:text_draft_version_id])
      else
        @draft_version = @draft_versions_list&.last
      end

      if @current_section == "all_drafts_annotations"
        @annotations = @draft_version.annotations
      end

      if @current_section == "annotations"
        @annotation = Legislation::Annotation.find(params[:annotation_id])

        @commentable = @annotation

        annotations = [@commentable]

        @valid_orders = %w[most_voted newest oldest]
        @current_order = @valid_orders.include?(params[:order]) ? params[:order] : @valid_orders.first

        @comment_tree = MergedCommentTree.new(annotations, params[:page], @current_order)
        set_comment_flags(@comment_tree.comments)
      end
    end

    def set_budget_phase_footer_tab_variables
      @budget = @projekt_phase.budget
      return if @budget.blank?

      @heading = @budget.heading

      @all_resources = []

      @valid_filters = @budget.investments_filters
      params[:filter] ||= @budget.default_investments_filter
      @current_filter = @valid_filters.include?(params[:filter]) ? params[:filter] : "all"

      @valid_orders = @projekt_phase.investment_orders
      @valid_orders.delete("total_votes") unless @budget.current_phase.kind.in?(["selecting", "valuating",
  "publishing_prices"])
      @valid_orders.delete("ballot_line_weight") unless @budget.current_phase.kind == "balloting" && !@projekt_phase.setting("feature.resource.hide_ballots_count").enabled?

      sort_option = @projekt_phase.setting("selectable_setting.general.default_order")

      @current_order =
        if @valid_orders.include?(params[:order])
          params[:order]
        elsif sort_option.present? && @valid_orders.include?(sort_option.value)
          sort_option.value
        else
          @valid_orders.first
        end

      if @budget.current_phase.kind == "finished"
        if @budget.voting_style == "distributed"
          @current_order = "ballot_line_weight"
        elsif @budget.voting_style == "approval" || @budget.voting_style == "knapsack"
          @current_order = "ballots"
        end
      end

      if @budget.current_phase.kind == "finished" && can?(:read_results, @budget)
        params[:section] ||= "results"
      end

      # con-1036
      if @budget.current_phase.kind == "publishing_prices" && @budget.show_results_after_first_vote?
        @current_filter = "selected"
      end
      # con-1036

      if params[:section] == "results" && can?(:read_results, @budget)
        @investments = Budget::Result.new(@budget, @budget.heading).investments
      elsif params[:section].in?(["key_metrics", "analysis", "evaluation", "ai_evaluation"]) && can_view_budget_stats_section?(params[:section])
        @stats = @projekt_phase
        @investments = @budget.investments
      else
        query = Budget::Ballot.where(user: current_user, budget: @budget)
        @ballot = @budget.balloting? ? query.first_or_create!(conditional: ballot_conditional?) : query.first_or_initialize(conditional: ballot_conditional?)

        @resources = @budget.investments

        # Search term and filters narrow together.
        @resources = @resources.search(params[:search]) if params[:search].present?
        take_by_projekt_labels
        take_by_sentiment

        @investments = @budget.filter_investments(@resources, @current_filter)
        @investment_ids = @investments.ids
        @investment_coordinates = MapLocation.with_investment_associations
  .where(mappable_id: @investment_ids).map(&:features_json_data)
        @investment_coordinates += MasterportalPin.standalone_features_for_phase(@projekt_phase)
        @investments = @investments.perform_sort_by(@current_order, session[:random_seed])
                                   .preload(map_location: { card_image_attachment: :blob })
                                   .page(params[:page]).per(24)
      end

      if helpers.browse_mode_in_projekt_footer_tab?(@projekt_phase)
        @investments = @investments.page(params[:resource_browse_mode_page]).per(1)
        @investment = @investments.first

        if @investment.present?
          @comment_tree = CommentTree.new(@investment, params[:page], "newest")
          set_comment_flags(@comment_tree.comments)
        end
      end
    end

    def set_milestone_phase_footer_tab_variables
      @current_milestone = @projekt_phase.milestones
                                   .where("publication_date < ?", Time.zone.today)
                                   .order(publication_date: :desc)
                                   .first

      order_newest = @projekt_phase.settings.find_by(key: "feature.general.newest_first").value.present?
      @milestones_publication_date_order = order_newest ? :desc : :asc
    end

    def set_projekt_notification_phase_footer_tab_variables
      @projekt_notifications = @projekt_phase.projekt_notifications
    end

    def set_point_of_interest_phase_footer_tab_variables
      @pin_coordinates = MapData::PointOfInterestPhase.call(
        projekt_phase: @projekt_phase,
        category_ids: params[:category_ids]
      )
    end

    def set_newsfeed_phase_footer_tab_variables
      @rss_id = @projekt_phase.settings.find_by(key: "option.general.newsfeed_id").value
      @rss_type = @projekt_phase.settings.find_by(key: "option.general.newsfeed_type").value
    end

    # As the overview of events: opens on what is coming (else on all), with the search;
    # what is coming in the order of the phase's setting, all and past ones latest first.
    def set_event_phase_footer_tab_variables
      @valid_filters = ProjektEvent::FILTERS
      events = @projekt_phase.projekt_events
      events = events.search(params[:search]) if params[:search].present?
      @current_filter = ProjektEvent.list_filter(events, params[:filter])
      order =
        if @current_filter != "incoming" || @projekt_phase.feature?("general.reverse_order_for_incoming_events")
          :desc
        else
          :asc
        end

      @projekt_events = events.send("sort_by_#{@current_filter}")
                              .reorder(datetime: order)
                              .includes(:translations, :projekt_phase)
      # The old design shows every event and has no page numbers.
      @projekt_events = @projekt_events.page(params[:page]).per(10) if Setting.new_design_enabled?
    end

    def set_question_phase_footer_tab_variables
      projekt_questions = @projekt_phase.questions.root_questions

      if @projekt_phase.question_list_enabled?
        @projekt_questions = projekt_questions
      else
        @projekt_question = projekt_questions.first
        @commentable = @projekt_question

        @valid_orders = %w[most_voted newest oldest]
        @current_order = @valid_orders.include?(params[:order]) ? params[:order] : @valid_orders.first

        @comment_tree = CommentTree.new(@commentable, params[:page], @current_order)

        if @commentable.present?
          set_comment_flags(@comment_tree.comments)
        end

        @projekt_question_answer = @projekt_question&.answer_for_user(current_user) || ProjektQuestionAnswer.new
      end
    end

    def set_argument_phase_footer_tab_variables
      @projekt_arguments_pro = @projekt_phase.projekt_arguments.pro.order(created_at: :desc)
      @projekt_arguments_cons = @projekt_phase.projekt_arguments.cons.order(created_at: :desc)
    end

    def set_mitmachbox_phase_footer_tab_variables
      # The evaluation tabs read stored data only: no call to the platform.
      return if params[:section].in?(%w[evaluation ai_evaluation])

      @mitmachbox_survey = Mitmachbox::VisitOrder.apply(
        Mitmachbox::PublicSurveyService.call(@projekt_phase), session
      )
      return if @mitmachbox_survey.blank?

      @mitmachbox_language = Mitmachbox::FormLanguage.resolve(
        requested: params[:mitmachbox_lang], locale: I18n.locale, languages: @mitmachbox_survey["languages"]
      )
      @mitmachbox_already_answered =
        @projekt_phase.answered_by?(current_user, @mitmachbox_survey["version_id"])
      @mitmachbox_draft = take_mitmachbox_draft
      @mitmachbox_confirmation_hint = mitmachbox_confirmation_hint
    end

    # The answers of a refused or failed submission
    # (MitmachboxResponsesController#keep_answers), shown once.
    def take_mitmachbox_draft
      draft = session[:mitmachbox_draft]
      return unless draft.is_a?(Hash) && draft["phase_id"] == @projekt_phase.id

      session.delete(:mitmachbox_draft)
      draft
    end

    # Under "Bestätigung" an answer counts only if Consul vouches for it
    # (Mitmachbox::ConfirmationFor); it is accepted either way, so the form
    # says beforehand what would make it count.
    def mitmachbox_confirmation_hint
      return unless @mitmachbox_survey["duplicate_protection"] == "confirmation"
      return if Mitmachbox::ConfirmationFor.call(user: current_user, phase: @projekt_phase)

      if current_user.blank? || current_user.guest?
        "sign_in"
      elsif @projekt_phase.confirmation_level == "verified"
        "verify"
      end
    end

    def set_iframe_phase_footer_tab_variables
      @iframe_url = @projekt_phase.settings.find { |s| s.key == "option.general.iframe_url" }.value
      @iframe_width = @projekt_phase.settings.find { |s| s.key == "option.general.iframe_width" }.value
      @iframe_height = @projekt_phase.settings.find { |s| s.key == "option.general.iframe_height" }.value
    end

    def set_livestream_phase_footer_tab_variables
      @all_livestreams = @projekt_phase.projekt_livestreams.order(created_at: :desc)
      @current_projekt_livestream = @all_livestreams.first
      @other_livestreams = @all_livestreams.select(:id, :title)
    end

    def set_formular_phase_footer_tab_variables
      @formular = @projekt_phase.formular

      if params[:token].present?
        @recipient = FormularFollowUpLetterRecipient.find_by(subscription_token: params[:token])
        return unless @recipient.present? && @recipient.formular.id == @formular.id

        @formular_fields = @formular.formular_fields.follow_up.each(&:set_custom_attributes)
        @formular_answer = @recipient.formular_answer
        @formular_answer.answer_errors ||= {}
      elsif !@formular.past_cutoff_date?
        @formular_fields = @formular.formular_fields.primary.each(&:set_custom_attributes)
        @formular_answer = @formular.formular_answers.new
        @formular_answer.answer_errors ||= {}
      end
    end

    def footer_tab_visible?
      return true if helpers.show_admin_controls_for_projekt?(@projekt)

      (@projekt.visible_for?(current_user) || projekt_previewable?(@projekt)) &&
        @projekt.projekt_phases.active.frontend_visible.exists?(@projekt_phase.id)
    end

    # A requested phase outside the viewer's scope (hidden, inactive) falls
    # back to the configured default tab before the first visible phase.
    def get_default_projekt_phase(requested_phase_id = nil)
      scope = helpers.footer_projekt_phases(@projekt)

      @default_projekt_phase =
        phase_in_scope(scope, requested_phase_id) ||
        phase_in_scope(scope, configured_default_phase_id) ||
        scope.first
    end

    def phase_in_scope(scope, phase_id)
      return if phase_id.blank?

      scope.find_by(id: phase_id)
    end

    def configured_default_phase_id
      ProjektSetting
        .find_by(projekt: @projekt, key: "projekt_custom_feature.default_footer_tab")
        &.value
    end

    # A section the viewer cannot see falls back to the phase overview, so a
    # stale ?section= never leaves the footer blank.
    def reset_unavailable_footer_section
      evaluation_tab = FOOTER_EVALUATION_SECTION_TABS[params[:section].to_s]
      return if evaluation_tab.nil?
      return if footer_evaluation_section_available?(evaluation_tab)

      params.delete(:section)
    end

    def footer_evaluation_section_available?(evaluation_tab)
      if evaluation_tab == "poll_stats" && !footer_poll_stats_present?
        return false
      end

      helpers.footer_evaluation_tab_available?(@projekt_phase, evaluation_tab)
    end

    def footer_poll_stats_present?
      @projekt_phase.is_a?(ProjektPhase::VotingPhase) &&
        @projekt_phase.polls.for_public_render.exists?
    end

    def set_resources(resource_model)
      @resources = resource_model.all

      @resources = @current_order == "recommendations" && current_user.present? ? @resources.recommendations(current_user) : @resources.for_render
      @resources = @resources.search(@search_terms) if @search_terms.present?
      @resources = @resources.filter_by(@advanced_search_terms)
    end

    def resource_model
      SiteCustomization::Page
    end

    def resource_name
      "page"
    end

    def ballot_conditional?
      return false unless current_user.present?

      @projekt_phase.user_status == "verified" &&
        current_user.verified_at.nil? &&
        helpers.projekt_phase_feature?(@projekt_phase, "resource.conditional_balloting")
    end

    # The themes also show while the statistics of the budget are off.
    def can_view_budget_stats_section?(section)
      return true if section == "ai_evaluation" && @projekt_phase.public_evaluation_themes?

      can?(:read_stats, @budget) && can_view_stats_section?(section, @projekt_phase)
    end

    def can_view_stats_section?(section, phase)
      return true if current_user&.administrator? || current_user&.projekt_manager?

      case section
      when "key_metrics"
        phase.feature?("general.public_kpi_stats")
      when "analysis"
        phase.feature?("general.public_ai_stats")
      when "evaluation"
        helpers.footer_evaluation_tab_public_visible?(phase, "stats")
      when "ai_evaluation"
        helpers.footer_evaluation_tab_public_visible?(phase, "ai")
      else
        false
      end
    end
end

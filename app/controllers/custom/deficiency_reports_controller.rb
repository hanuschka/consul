class DeficiencyReportsController < ApplicationController
  include FeatureFlags
  include Translatable
  include MapLocationAttributes
  include ImageAttributes
  include DocumentAttributes
  include DeficiencyReportsHelper
  include DeficiencyReportAiCategorization
  include Search
  include OnBehalfOfAccountLinking

  before_action :ensure_submissions_open, only: [:new, :create]
  before_action :authenticate_user!, except: [:index, :show, :json_data, :blocked]
  before_action :load_categories
  before_action :set_view, only: :index
  before_action :destroy_map_location_association, only: :update

  feature_flag :deficiency_reports

  load_and_authorize_resource except: :blocked
  skip_authorization_check only: :blocked

  has_orders ->(c) { DeficiencyReport.deficiency_report_orders }, only: :index
  has_orders %w[newest most_voted oldest], only: :show

  helper_method :resource_model, :resource_name

  def index
    @deficiency_reports = @deficiency_reports.admin_accepted

    @categories = DeficiencyReport::Category.all.order(created_at: :asc)
    @selected_categories_ids = (params[:dr_categories] || '').split(',')

    @statuses = DeficiencyReport::Status.all.order(given_order: :asc)
    @selected_status_id = (params[:dr_status] || '').split(',').first

    @selected_officer = params[:dr_officer]

    @deficiency_reports = @deficiency_reports.search(@search_terms) if @search_terms.present?

    filter_by_categories if @selected_categories_ids.present?
    filter_by_selected_status if @selected_status_id.present?
    filter_by_selected_officer if @selected_officer.present?
    filter_by_archived_status
    filter_by_my_posts

    if request.format.json?
      render json: JSON.generate(
        MapLocation.flatten_feature_collections(
          all_deficiency_report_map_locations(@deficiency_reports)
        )
      )

      return
    end

    @deficiency_reports = @deficiency_reports.send("sort_by_#{@current_order}")
                                             .preload(map_location: { card_image_attachment: :blob })
                                             .page(params[:page])

    @deficiency_reports_map_pin_count = deficiency_report_map_locations_count(@deficiency_reports)

    @deficiency_reports_coordinates =
      if @deficiency_reports_map_pin_count <= Shared::MapComponent::LAZY_LOAD_THRESHOLD
        all_deficiency_report_map_locations(@deficiency_reports)
      else
        []
      end

    set_deficiency_report_votes(@deficiency_reports)

    respond_to do |format|
      format.html do
        if Setting.new_design_enabled?
          render :index_new
        else
          render :index
        end
      end

      format.csv do
        redirect_to deficiency_reports_path and return unless current_user&.administrator?

        formated_time = Time.current.strftime("%d-%m-%Y-%H-%M-%S")
        send_data CsvServices::DeficiencyReportsExporter.call(@deficiency_reports),
          filename: "deficiency_reports-#{formated_time}.csv"
      end
    end
  end

  def show
    @commentable = @deficiency_report
    @comment_tree = CommentTree.new(@deficiency_report, params[:page], @current_order)
    set_comment_flags(@comment_tree.comments)
    set_deficiency_report_votes(@deficiency_reports)

    if Setting.new_design_enabled?
      render :show_new
    else
      render :show
    end
  end

  def new
    @deficiency_report = DeficiencyReport.new
  end

  def blocked
    answer = DeficiencyReport::ConfirmationPopupAnswer.find_by(id: params[:answer_id])
    notice = answer&.flash_notice.presence
    flash[:notice] = notice if notice
    redirect_back(fallback_location: deficiency_reports_path)
  end

  def create
    if deficiency_report_params.dig("image_attributes", "cached_attachment").blank?
      filtered_deficiency_report_params = deficiency_report_params.except("image_attributes")
    else
      filtered_deficiency_report_params = deficiency_report_params
    end

    @deficiency_report = DeficiencyReport.new(
      filtered_deficiency_report_params.merge(
        author: current_user,
        status: DeficiencyReport::Status.default,
        status_changed_at: Time.zone.now
      )
    )

    @deficiency_report.recorded_by = current_user if @deficiency_report.on_behalf_of.present?

    categorize_with_ai(@deficiency_report)

    if @deficiency_report.valid? && link_on_behalf_of_account(@deficiency_report) && @deficiency_report.save
      if @deficiency_report.on_behalf_of.present?
        @deficiency_report.assign_responsible_on_filing(current_user)
      else
        @deficiency_report.assign_default_responsible
      end
      DeficiencyReports::SubmissionNotificationService.call(@deficiency_report)
      redirect_to deficiency_report_path(@deficiency_report), notice: t("custom.deficiency_reports.create.flash_success")
    else
      render :new
    end
  end

  def destroy
    @deficiency_report.destroy

    redirect_to deficiency_reports_path
  end

  def vote
    @deficiency_report.register_vote(current_user, params[:value])
    set_deficiency_report_votes(@deficiency_report)
  end

  def notify_officer_about_new_comments
    return unless @deficiency_report.responsible.present?

    enable = ["1", "true"].include?(deficiency_report_params[:notify_officer_about_new_comments])
    datetime = enable ? Time.current : nil

    if @deficiency_report.update!(
      notify_officer_about_new_comments: deficiency_report_params[:notify_officer_about_new_comments],
      notified_officer_about_new_comments_datetime: datetime
    ) && enable && @deficiency_report.comments.any?
      last_comment_date = @deficiency_report.comments.last.created_at
      last_comment_date_expanded = last_comment_date - 5.minutes
      new_comments = @deficiency_report.comments.created_after_date(last_comment_date_expanded)

      if new_comments.any?
        NotificationServices::NewCommentsDeficiencyReportsNotification.deliver(
          @deficiency_report, last_comment_date_expanded, initial: true
        )
      end
    end

    head :ok
  end

  def json_data
    image_url = url_for @deficiency_report.image.attachment_variant(
                  resize_to_fill: MapLocation::MAP_POPUP_STANDARD_IMAGE_SIZE,
                  format: "jpeg",
                  saver: { interlace: "JPEG", quality: 80 }
                ) if @deficiency_report.image&.attachment&.attached?

    data = {
      resource_type: "deficiency_report",
      id: @deficiency_report.id,
      image_url: image_url,
      image_ai_label_html: helpers.ai_image_label_html(@deficiency_report.image),
      image_credit_html: helpers.image_credit_html(@deficiency_report.image),
      title: @deficiency_report.title,
      card: helpers.map_popup_card(@deficiency_report)
    }.to_json

    respond_to do |format|
      format.json { render json: data }
    end
  end

  private

  def ensure_submissions_open
    return if DeficiencyReport.submissions_open?

    redirect_to deficiency_reports_path,
      notice: t("custom.deficiency_reports.submissions_closed")
  end

  def filter_by_my_posts
    return unless params[:my_posts_filter] == 'true'

    @deficiency_reports = @deficiency_reports.by_author(current_user&.id)
  end

  def load_categories
    @categories = Tag.category.order(:name)
  end

  def deficiency_report_params
    attributes = [:video_url,
                  :terms_of_service, :terms_data_storage, :terms_data_protection, :terms_general, :resource_terms,
                  :deficiency_report_category_id,
                  :deficiency_report_subcategory_id,
                  :notify_officer_about_new_comments,
                  :on_behalf_of, :on_behalf_of_company_name, :on_behalf_of_email,
                  :deficiency_report_intake_channel_id,
                  map_location_attributes: map_location_attributes,
                  documents_attributes: document_attributes,
                  image_attributes: image_attributes]

    params.require(:deficiency_report).permit(attributes, translation_params(DeficiencyReport, except: [:official_answer, :reporter_answer]))
  end

  def destroy_map_location_association
    map_location = params[:deficiency_report][:map_location_attributes]
    if map_location && (map_location[:longitude] && map_location[:latitude]).blank? && !map_location[:id].blank?
      MapLocation.destroy(map_location[:id])
    end
  end

  def filter_by_categories
    @deficiency_reports = @deficiency_reports.where(category: @selected_categories_ids)
  end

  def filter_by_selected_status
    @deficiency_reports = @deficiency_reports.where(status: @selected_status_id)
  end

  def filter_by_archived_status
    @deficiency_reports = params[:dr_archived_status].present? ? @deficiency_reports.archived : @deficiency_reports.not_archived
  end

  def filter_by_selected_officer
    return if @selected_officer != "current_user"
    return if !officer_filter_available?

    @deficiency_reports = @deficiency_reports.assigned_to_officer(current_user.deficiency_report_officer)
  end

  def officer_filter_available?
    return false if current_user.blank?

    current_user.deficiency_report_officer? || current_user.administrator?
  end

  def set_view
    @view = (params[:view] == "minimal") ? "minimal" : "default"
  end

  def resource_name
    "deficiency_report"
    #@resource_name ||= resource_model.to_s.downcase
  end

  def resource_model
    DeficiencyReport
  end
end

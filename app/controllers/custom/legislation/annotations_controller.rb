load Rails.root.join("app", "controllers", "legislation", "annotations_controller.rb")

class Legislation::AnnotationsController < Legislation::BaseController
  COMMENT_ORDERS = %w[most_voted newest oldest].freeze

  helper_method :dt_text_thread?

  def comments
    @annotation = Legislation::Annotation.find(params[:annotation_id])
    @current_projekt = @annotation.draft_version.process.projekt
    @legislation_phase = @annotation.draft_version.process.projekt_phase
    @comment = @annotation.comments.new

    if dt_text_thread?
      # The comments of a passage beside the text of a project page (DtLegislationTextHelper):
      # the whole thread, sorted and paged here. The comment views ask @commentable whether one
      # may answer.
      @commentable = @annotation
      @valid_orders = COMMENT_ORDERS.dup
      @current_order = @valid_orders.include?(params[:order]) ? params[:order] : @valid_orders.first
      @comment_tree = CommentTree.new(@annotation, params[:page], @current_order)
      set_comment_flags(@comment_tree.comments)
    else
      params[:projekt_phase_id] = @annotation.draft_version.projekt_phase.id
    end
  end

  def new_comment
    @draft_version = Legislation::DraftVersion.find(params[:draft_version_id])
    @annotation = @draft_version.annotations.find(params[:annotation_id])
    @comment = @annotation.comments.new(body: params[:comment][:body], user: current_user)

    @current_projekt = @draft_version.process.projekt #custom line
    if @comment.save
      NotificationServices::NewCommentNotifier.call(@comment.id) # custom
      @comment = @annotation.comments.new
    end

    respond_to do |format|
      format.js { render :new_comment }
    end
  end

  private

    # Requests of the text participation in the new design (App.DtLegislationText) say so in a
    # header; the pages of the old design get the answers they always had.
    def dt_text_thread?
      request.headers["X-Dt-Text"].present?
    end
end

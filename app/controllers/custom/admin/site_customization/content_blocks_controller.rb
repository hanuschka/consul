load Rails.root.join(
  "app", "controllers", "admin", "site_customization", "content_blocks_controller.rb"
)

class Admin::SiteCustomization::ContentBlocksController
  include AiErrorHandling
  include SiteContentBlocksAiActions
  include ContentBlockVisibilityParams

  # The core controller names this resource, so a nameless skip would never
  # match it and CanCan would keep loading the content block underneath.
  skip_load_and_authorize_resource :content_block, only: [
    :update_inline, :change_with_ai,
    :generate_with_ai, :ai_generation_status, :cancel_ai_generation
  ]

  # The core list, without the blocks no page renders any more (ContentBlock::RETIRED_KEYS).
  def index
    @content_blocks = SiteCustomization::ContentBlock.offered_for_editing.order(:name, :locale)
    @headings_content_blocks = Budget::ContentBlock.all
    @html_settings = Setting.all.group_by(&:type)["html"]
  end

  def update_inline
    @content_block = SiteCustomization::ContentBlock.find(params[:id])
    authorize!(:update, @content_block)

    update_params = {}
    update_params[:body] = params[:html] if params.key?(:html)
    update_params[:margin_bottom] = params[:margin_bottom] if params.key?(:margin_bottom)
    update_params.merge!(content_block_visibility_params)

    if @content_block.update(update_params)
      render json: {
        body: @content_block.body,
        stripped: @content_block.body_stripped?,
        visibility: @content_block.visibility_state,
        status: { message: I18n.t("admin.site_customization.content_blocks.update.notice") }
      }
    else
      render json: { message: I18n.t("admin.site_customization.content_blocks.update.error") }, status: :unprocessable_entity
    end
  end
end

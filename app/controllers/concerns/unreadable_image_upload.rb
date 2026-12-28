module UnreadableImageUpload
  extend ActiveSupport::Concern

  included do
    rescue_from "MiniMagick::Error", "MiniMagick::Invalid", with: :render_unreadable_image
  end

  private

    def render_unreadable_image(exception)
      Rails.logger.error("[#{self.class.name}] image upload could not be read: #{exception.message}")

      message = I18n.t("files.upload_unreadable_image", locale: current_locale)

      render json: { error: { message: message }}, status: :unprocessable_entity
    end
end

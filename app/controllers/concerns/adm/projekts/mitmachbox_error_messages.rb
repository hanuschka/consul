# Maps a Mitmachbox::Error to its German/English admin text. Kept apart from
# MitmachboxErrorHandling so controllers that only need the text (attribute
# editor, duration save) do not pick up its rescue_from.
module Adm::Projekts::MitmachboxErrorMessages
  API_ERROR_MESSAGE_KEYS = {
    "branch_order_violation" => "branch_order",
    "condition_order_violation" => "condition_order",
    "condition_dependency" => "condition_dependency",
    "random_position_logic" => "random_position_conflict",
    "random_position_partial_skip" => "random_position_conflict",
    "survey_not_started" => "survey_not_started",
    "translations_incomplete" => "translations_incomplete",
    "easy_language_unreviewed" => "easy_language_unreviewed",
    "version_immutable" => "version_immutable",
    "translation_running" => "translation_running",
    "unknown_language" => "unknown_language",
    "project_archived" => "project_archived",
    "invalid_project" => "invalid_project",
    "foreign_project" => "foreign_project",
    "building_block_exists" => "building_block_exists",
    "duplicate_protection_locked" => "duplicate_protection_locked",
    "invalid_duplicate_protection" => "invalid_duplicate_protection",
    "codes_off" => "codes_off",
    "batch_used" => "batch_used",
    "invalid_count" => "invalid_count",
    "too_many" => "too_many",
    "field_not_allowed" => "field_not_allowed",
    "tafel_format" => "tafel_format",
    "upload_busy" => "upload_busy",
    "dauertafel_missing" => "dauertafel_missing",
    "print_orders_disabled" => "print_orders_disabled",
    "email_required" => "email_required",
    "image_unavailable" => "file_unavailable",
    "pdf_unavailable" => "file_unavailable",
    "schedule_unsupported" => "schedule_unsupported",
    "wifi_unsupported" => "wifi_unsupported",
    "assignment_inactive" => "assignment_inactive"
  }.freeze

  private

    def mitmachbox_error_message(error)
      message_key = API_ERROR_MESSAGE_KEYS[error.api_code]
      message_key = "single_open_answer" if message_key.nil? && second_open_answer?(error)
      return t("adm.projekts.mitmachbox.errors.#{message_key}") if message_key

      case error
      when Mitmachbox::ConnectionError
        t("adm.projekts.mitmachbox.errors.connection")
      when Mitmachbox::AuthError
        t("adm.projekts.mitmachbox.errors.auth")
      when Mitmachbox::ForbiddenError
        t("adm.projekts.mitmachbox.errors.forbidden")
      when Mitmachbox::NotFoundError
        t("adm.projekts.mitmachbox.errors.not_found")
      when Mitmachbox::ConflictError
        t("adm.projekts.mitmachbox.errors.conflict", message: error.api_message)
      when Mitmachbox::ValidationError
        t("adm.projekts.mitmachbox.errors.validation", message: error.api_message)
      else
        t("adm.projekts.mitmachbox.errors.generic")
      end
    end

    # The platform has no code of its own for a second free-text option: it
    # answers with a plain record validation on the open_answer attribute.
    def second_open_answer?(error)
      return false unless error.is_a?(Mitmachbox::ValidationError)

      messages = error.details.is_a?(Hash) ? Array(error.details["open_answer"]) : []
      messages.any? { |message| message.to_s.include?("already set") }
    end
end

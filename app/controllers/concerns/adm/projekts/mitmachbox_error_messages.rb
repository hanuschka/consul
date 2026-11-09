# Maps a Mitmachbox::Error to its German/English admin text. Kept apart from
# MitmachboxErrorHandling so controllers that only need the text (attribute
# editor, duration save) do not pick up its rescue_from.
module Adm::Projekts::MitmachboxErrorMessages
  API_ERROR_MESSAGE_KEYS = {
    "branch_order_violation" => "branch_order",
    "condition_order_violation" => "condition_order",
    "condition_dependency" => "condition_dependency",
    "survey_not_started" => "survey_not_started",
    "translations_incomplete" => "translations_incomplete",
    "project_archived" => "project_archived",
    "invalid_project" => "invalid_project",
    "foreign_project" => "foreign_project"
  }.freeze

  private

    def mitmachbox_error_message(error)
      message_key = API_ERROR_MESSAGE_KEYS[error.api_code]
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
end

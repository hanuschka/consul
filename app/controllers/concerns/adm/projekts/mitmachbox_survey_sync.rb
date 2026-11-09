# Keeps the remote survey in step with a Mitmachbox phase edited in the admin.
# The sync runs in the request, after the phase is saved; a failure comes back
# as a turbo stream appended to flash-messages (like the WhatsApp webhook
# warning), never as an error response.
module Adm::Projekts::MitmachboxSurveySync
  extend ActiveSupport::Concern
  include Adm::Projekts::MitmachboxErrorMessages

  private

    # Returns a turbo stream to render with the response, or nil when there is
    # nothing to say (sync done, or phase not synced at all).
    def sync_mitmachbox_survey(projekt_phase)
      return unless projekt_phase.is_a?(::ProjektPhase::MitmachboxPhase)

      result = ::Mitmachbox::SyncRemoteSurveyService.call(projekt_phase: projekt_phase, acting_user: current_user)
      return if result.success?

      turbo_stream.append(
        "flash-messages",
        ::Kern::FlashComponent.new(
          flash: { alert: t("adm.projekts.mitmachbox.sync_failed", message: mitmachbox_error_message(result.error)) }
        )
      )
    end
end

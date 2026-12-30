# Keeps the remote survey in step with a Mitmachbox phase edited in the admin.
# The sync runs in the request, after the phase is saved; a failure comes back
# as a turbo stream appended to flash-messages (like the WhatsApp webhook
# warning), never as an error response. A survey whose platform project
# belongs elsewhere is not changed on the platform and says so in a notice.
module Adm::Projekts::MitmachboxSurveySync
  extend ActiveSupport::Concern
  include Adm::Projekts::MitmachboxErrorMessages

  private

    # Returns a turbo stream to render with the response, or nil when there is
    # nothing to say (sync done, or phase not synced at all). include_schedule:
    # whether the run dates go along (only the Laufzeit save sends them).
    def sync_mitmachbox_survey(projekt_phase, include_schedule:)
      return unless projekt_phase.is_a?(::ProjektPhase::MitmachboxPhase)

      result = ::Mitmachbox::SyncRemoteSurveyService.call(
        projekt_phase: projekt_phase, acting_user: current_user, include_schedule: include_schedule
      )
      flash = mitmachbox_sync_flash(result)
      return if flash.nil?

      turbo_stream.append("flash-messages", ::Kern::FlashComponent.new(flash: flash))
    end

    def mitmachbox_sync_flash(result)
      if !result.success?
        { alert: t("adm.projekts.mitmachbox.sync_failed", message: mitmachbox_error_message(result.error)) }
      elsif result.note == :foreign_project
        { notice: t("adm.projekts.mitmachbox.sync_foreign_project") }
      end
    end
end

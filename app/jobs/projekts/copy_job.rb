class Projekts::CopyJob < ApplicationJob
  queue_as :default

  def perform(source_projekt_id, copy_projekt_id)
    copy = Projekt.find_by(id: copy_projekt_id)
    return if copy.blank?

    source = Projekt.find_by(id: source_projekt_id)

    # Without this the copy would sit in "processing" forever and the admin's
    # poller would spin until it gives up.
    if source.blank?
      Projekts::RecordCopyOutcome.call(projekt: copy, error: "source projekt no longer exists")
      return
    end

    result = Projekts::CopyService.call(source: source, copy: copy)

    Projekts::RecordCopyOutcome.call(projekt: copy, result: result)

    # After the outcome is recorded, so nothing on the Mitmachbox side can
    # change how the copy ended.
    create_mitmachbox_surveys(copy) if result&.success?
  rescue StandardError => e
    Rails.logger.error("[Projekts::CopyJob] failed: #{e.class}: #{e.message}")

    if defined?(Sentry)
      Sentry.capture_exception(e, extra: { copy_projekt_id: copy_projekt_id })
    end

    Projekts::RecordCopyOutcome.call(projekt: copy, error: e)
  end

  private

    # The copier drops mitmachbox_survey_id (the copy must not share the
    # source's survey), so each copied Mitmachbox phase gets a fresh, empty one.
    # A failure leaves the phase as it was before: "Noch keine Umfrage angelegt"
    # with its button, and the copy as it ended.
    def create_mitmachbox_surveys(copy)
      return unless Mitmachbox.configured?

      phases = copy.projekt_phases.where(type: "ProjektPhase::MitmachboxPhase")
      return if phases.empty?

      if copy.author.blank?
        Rails.logger.warn("[Mitmachbox] remote survey creation skipped for copy #{copy.id}: copy has no author")
        return
      end

      phases.each do |phase|
        Mitmachbox::CreateRemoteSurveyService.call(projekt_phase: phase, acting_user: copy.author)
      rescue Mitmachbox::Error => e
        Rails.logger.warn("[Mitmachbox] remote survey creation deferred for copied phase #{phase.id}: #{e.message}")
      rescue StandardError => e
        # Past RecordCopyOutcome: the perform-level rescue would mark a finished copy as failed.
        Rails.logger.error("[Mitmachbox] remote survey creation failed for copied phase #{phase.id}: #{e.class}: #{e.message}")
        Sentry.capture_exception(e, extra: { copy_projekt_id: copy.id, projekt_phase_id: phase.id }) if defined?(Sentry)
      end
    end
end

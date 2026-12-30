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
    create_mitmachbox_surveys(copy, result.id_map) if result&.success?
  rescue StandardError => e
    Rails.logger.error("[Projekts::CopyJob] failed: #{e.class}: #{e.message}")

    if defined?(Sentry)
      Sentry.capture_exception(e, extra: { copy_projekt_id: copy_projekt_id })
    end

    Projekts::RecordCopyOutcome.call(projekt: copy, error: e)
  end

  private

    # The copier drops mitmachbox_survey_id (the copy must not share the
    # source's survey), so each copied Mitmachbox phase gets its own: a platform
    # copy of the source phase's survey with its questions, or an empty one when
    # the source has none or the platform refuses the copy. A failure leaves the
    # phase as it was before: "Noch keine Umfrage angelegt" with its button, and
    # the copy as it ended.
    def create_mitmachbox_surveys(copy, id_map)
      return unless Mitmachbox.configured?

      phases = copy.projekt_phases.where(type: "ProjektPhase::MitmachboxPhase")
      return if phases.empty?

      if copy.author.blank?
        Rails.logger.warn("[Mitmachbox] remote survey creation skipped for copy #{copy.id}: copy has no author")
        return
      end

      phases.each do |phase|
        provide_mitmachbox_survey(phase, source_phase_for(phase, id_map), copy.author)
      rescue Mitmachbox::Error => e
        Rails.logger.warn("[Mitmachbox] remote survey creation deferred for copied phase #{phase.id}: #{e.message}")
      rescue StandardError => e
        # Past RecordCopyOutcome: the perform-level rescue would mark a finished copy as failed.
        Rails.logger.error("[Mitmachbox] remote survey creation failed for copied phase #{phase.id}: #{e.class}: #{e.message}")
        Sentry.capture_exception(e, extra: { copy_projekt_id: copy.id, projekt_phase_id: phase.id }) if defined?(Sentry)
      end
    end

    # The id map records which source phase each copied one came from, so the
    # pairing never depends on phase order.
    def source_phase_for(phase, id_map)
      source_id = id_map&.source_id_for(ProjektPhase, phase.id)
      ProjektPhase.find_by(id: source_id) if source_id.present?
    end

    def provide_mitmachbox_survey(phase, source_phase, acting_user)
      if source_phase&.mitmachbox_survey_id.present?
        begin
          Mitmachbox::CopyRemoteSurveyService.call(
            source_phase: source_phase, copy_phase: phase, acting_user: acting_user
          )
          return
        rescue Mitmachbox::Error => e
          Rails.logger.warn("[Mitmachbox] survey copy refused for copied phase #{phase.id}, creating an empty one: #{e.message}")
        end
      end

      Mitmachbox::CreateRemoteSurveyService.call(projekt_phase: phase, acting_user: acting_user)
    end
end

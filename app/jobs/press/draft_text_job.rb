# Drafts one press text (Press::TextDraft) in the background and stores it in
# the project's press setting. The request that queued it stored a run_id with
# the kind's status "running"; the result is written only while that run_id is
# still the stored one, so an edit or a newer run is never overwritten. Any
# error (the AI provider, a timeout, an answer that is no JSON or no text)
# ends the run as "failed" and is not raised again: the admin sees
# texts.failed, and a retry would only pay for the same call twice.
class Press::DraftTextJob < ApplicationJob
  queue_as :default
  self.max_run_time = Ai::Settings::JOB_MAX_RUN_TIME

  def perform(projekt_id, kind, run_id, user_id = nil)
    projekt = Projekt.find_by(id: projekt_id)
    return if projekt.nil?

    content = Press::Content.new(projekt, acting_user: User.find_by(id: user_id))
    return unless running?(content, kind, run_id)

    result = Press::TextDraft.new(projekt, kind: kind, content: content).call
    content.finish_text!(kind, run_id, result)
  rescue StandardError => e
    fail_run(projekt, content, kind, run_id, e)
  end

  private

    def running?(content, kind, run_id)
      entry = content.text_entry(kind)

      entry.present? && entry["status"] == "running" && entry["run_id"] == run_id
    end

    def fail_run(projekt, content, kind, run_id, error)
      Rails.logger.error("[Press] Draft #{kind} of projekt ##{projekt&.id} failed: #{error.class}: #{error.message}")
      if defined?(Sentry)
        Sentry.capture_exception(error, extra: { projekt_id: projekt&.id, stage: "press_text", kind: kind })
      end

      content&.fail_text!(kind, run_id)
    rescue StandardError => e
      Rails.logger.error("[Press] Could not mark draft #{kind} of projekt ##{projekt&.id} as failed: #{e.class}")
    end
end

class Mitmachbox::PublicSurveyService
  # Short, because changes on the platform (publishing, schedule, closing)
  # do not expire it; a refused submission expires it at once.
  CACHE_TTL = 1.minute

  def self.call(projekt_phase)
    new(projekt_phase).call
  end

  def self.cache_key(survey_id)
    "mitmachbox/public_survey/#{survey_id}"
  end

  def self.expire!(survey_id)
    Rails.cache.delete(cache_key(survey_id)) if survey_id.present?
  end

  def initialize(projekt_phase)
    @projekt_phase = projekt_phase
  end

  def call
    return if survey_id.blank? || !Mitmachbox.configured?

    Rails.cache.fetch(self.class.cache_key(survey_id), expires_in: CACHE_TTL) { fetch }
  rescue Mitmachbox::Error => e
    Rails.logger.warn("[Mitmachbox] public survey unavailable for phase #{@projekt_phase.id}: #{e.message}")
    nil
  end

  private

    def survey_id
      @projekt_phase.mitmachbox_survey_id
    end

    def fetch
      survey = client.surveys.find(survey_id)
      version_ref = survey["current_version"]
      return if version_ref.blank?

      detail = client.versions.find(survey["id"], version_ref["id"])

      {
        "state" => survey["state"],
        "survey_id" => survey["id"],
        "version_id" => version_ref["id"],
        # "open", "confirmation" or "codes": what the form asks for besides the
        # answers. Questions keep random_position/random_options for VisitOrder.
        "duplicate_protection" => survey.dig("project", "duplicate_protection"),
        # The extra language codes of the version (German is always there),
        # their names and the platform's machine-translation note per language;
        # the texts sit in each question's prompt_i18n and option's label_i18n
        # (Mitmachbox::FormLanguage picks the current one).
        "languages" => languages(detail),
        "language_names" => detail["language_names"] || {},
        "machine_notes" => machine_notes(detail),
        "questions" => sorted_questions(detail)
      }
    end

    def languages(detail)
      Array(detail["languages"]).map(&:to_s)
    end

    def machine_notes(detail)
      ui_texts = detail["ui_texts"] || {}

      languages(detail).each_with_object({}) do |lang, notes|
        note = ui_texts.dig(lang, "machine_translated")
        notes[lang] = note unless note.nil?
      end
    end

    def sorted_questions(detail)
      (detail["questions"] || []).sort_by { |question| question["position"].to_i }.map do |question|
        question.merge(
          "options" => (question["options"] || []).sort_by { |option| option["position"].to_i }
        )
      end
    end

    def client
      @client ||= Mitmachbox::Client.new
    end
end

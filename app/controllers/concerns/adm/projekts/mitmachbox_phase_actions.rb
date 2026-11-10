# The Mitmachbox tabs of a phase (survey authoring/lifecycle, device
# deployments, results) — extracted from PhasesController, which routes all
# phase tabs as member actions.
module Adm::Projekts::MitmachboxPhaseActions
  extend ActiveSupport::Concern
  include Adm::Projekts::MitmachboxErrorHandling
  include Adm::Projekts::MitmachboxWorkingVersion

  MITMACHBOX_DUPLICATE_PROTECTION_LEVELS = %w[open confirmation codes].freeze
  MITMACHBOX_ACCESS_CODES_MAX = 2000
  # Publishing refusals that are explained on the questions tab, where the
  # languages and the Leichte Sprache review are.
  MITMACHBOX_PUBLISH_REFUSALS = %w[translations_incomplete easy_language_unreviewed].freeze
  # A flash lives in the session cookie, so it names only so many entries.
  MITMACHBOX_PUBLISH_MISSING_LIMIT = 10
  MITMACHBOX_PUBLISH_MISSING_TEXT_LENGTH = 60

  def mitmachbox_overview
    authorize_phase(:update?)
    @breadcrumbs = mitmachbox_breadcrumbs(t(".title"))

    load_mitmachbox_survey
  end

  def mitmachbox_questions
    authorize_phase(:update?)
    @breadcrumbs = mitmachbox_breadcrumbs(t(".title"))

    return unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?

    begin
      load_working_version
    rescue Mitmachbox::NotFoundError
      @survey_lost = true
    rescue Mitmachbox::Error => e
      @mitmachbox_error = e
    end
  end

  # Old bookmarks, mails and handbook links point here.
  def mitmachbox_survey
    authorize_phase(:update?)

    redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase), status: :moved_permanently
  end

  def mitmachbox_create_survey
    authorize_phase(:update?)
    @projekt_phase.update_columns(mitmachbox_survey_id: nil) if params[:reset].present?
    Mitmachbox::CreateRemoteSurveyService.call(projekt_phase: @projekt_phase, acting_user: current_user)

    redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase),
      notice: t("adm.projekts.mitmachbox.survey.created")
  end

  def mitmachbox_survey_state
    authorize_phase(:update?)
    state = params[:state]

    unless %w[draft open closed archived].include?(state)
      redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase),
        alert: t("adm.projekts.mitmachbox.errors.generic") and return
    end

    mitmachbox_client.surveys.update_state(@projekt_phase.mitmachbox_survey_id, state)
    Mitmachbox::PublicSurveyService.expire!(@projekt_phase.mitmachbox_survey_id)

    redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase),
      notice: t("adm.projekts.mitmachbox.survey.state_changed", state: t("adm.projekts.mitmachbox.survey.states.#{state}"))
  end

  def mitmachbox_box_participation
    authorize_phase(:update?)

    mitmachbox_client.surveys.update(@projekt_phase.mitmachbox_survey_id,
                                     box_participation: params[:box_participation] == "true")

    redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase),
      notice: t("adm.projekts.mitmachbox.survey.settings_saved")
  end

  # Opens in a new tab: the platform answers with a link only it can build, so
  # the button points here and this redirects there.
  def mitmachbox_preview
    authorize_phase(:update?)
    url = mitmachbox_client.preview_links.find(@projekt_phase.mitmachbox_survey_id)["url"].to_s

    if url.match?(%r{\Ahttps?://}i)
      redirect_to url, allow_other_host: true
    else
      redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase),
        alert: t("adm.projekts.mitmachbox.errors.generic")
    end
  end

  def mitmachbox_protection
    authorize_phase(:update?)
    level = params[:duplicate_protection]

    unless MITMACHBOX_DUPLICATE_PROTECTION_LEVELS.include?(level)
      redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase),
        alert: t("adm.projekts.mitmachbox.errors.invalid_duplicate_protection") and return
    end

    mitmachbox_client.surveys.update_protection(@projekt_phase.mitmachbox_survey_id,
                                                duplicate_protection: level,
                                                count_unconfirmed: params[:count_unconfirmed] == "1")
    # The citizen form reads the protection from the cached survey.
    Mitmachbox::PublicSurveyService.expire!(@projekt_phase.mitmachbox_survey_id)

    redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase),
      notice: t("adm.projekts.mitmachbox.survey.settings_saved")
  end

  # Consul-side only: which accounts the "confirmation" protection treats as
  # confirmed. Lives in a phase setting, not on the platform.
  def mitmachbox_confirmation_level
    authorize_phase(:update?)
    level = params[:confirmation_level]

    unless ProjektPhase::MitmachboxPhase::CONFIRMATION_LEVELS.include?(level)
      redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase),
        alert: t("adm.projekts.mitmachbox.errors.generic") and return
    end

    @projekt_phase.settings
      .find_or_initialize_by(key: ProjektPhase::MitmachboxPhase::CONFIRMATION_LEVEL_KEY)
      .update!(value: level)

    redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase),
      notice: t("adm.projekts.mitmachbox.survey.settings_saved")
  end

  def mitmachbox_access_codes
    authorize_phase(:update?)
    count = Integer(params[:count].to_s, 10, exception: false)

    unless count&.between?(1, MITMACHBOX_ACCESS_CODES_MAX)
      redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase),
        alert: t("adm.projekts.mitmachbox.errors.invalid_count") and return
    end

    mitmachbox_client.access_codes.create(@projekt_phase.mitmachbox_survey_id, count: count)

    redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase),
      notice: t("adm.projekts.mitmachbox.survey.access_codes_created")
  end

  def mitmachbox_access_code_batch
    authorize_phase(:update?)
    batch = mitmachbox_access_code_batch_param or return

    mitmachbox_client.access_codes.destroy(@projekt_phase.mitmachbox_survey_id, batch)

    redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase),
      notice: t("adm.projekts.mitmachbox.survey.access_code_batch_deleted")
  end

  def mitmachbox_access_code_pdf
    authorize_phase(:update?)
    batch = mitmachbox_access_code_batch_param or return
    pdf = mitmachbox_client.access_codes.pdf(@projekt_phase.mitmachbox_survey_id, batch)

    send_data pdf,
      filename: "teilnahmecodes-#{@projekt_phase.id}-#{batch}.pdf",
      type: "application/pdf"
  end

  def mitmachbox_publish_draft
    authorize_phase(:update?)
    survey = mitmachbox_client.surveys.find(@projekt_phase.mitmachbox_survey_id)
    draft = survey["draft_version"]

    if draft.blank?
      redirect_to mitmachbox_questions_adm_projekts_phase_path(@projekt_phase),
        alert: t("adm.projekts.mitmachbox.errors.not_found") and return
    end

    begin
      mitmachbox_client.versions.publish(survey["id"], draft["id"])
    rescue Mitmachbox::ValidationError => e
      raise unless MITMACHBOX_PUBLISH_REFUSALS.include?(e.api_code)

      redirect_to mitmachbox_questions_adm_projekts_phase_path(@projekt_phase),
        alert: mitmachbox_publish_refusal_message(e, survey["id"], draft["id"]) and return
    end
    Mitmachbox::PublicSurveyService.expire!(@projekt_phase.mitmachbox_survey_id)

    redirect_to mitmachbox_questions_adm_projekts_phase_path(@projekt_phase),
      notice: t("adm.projekts.mitmachbox.survey.published")
  end

  def mitmachbox_test_run
    authorize_phase(:update?)
    questions_tab_path = mitmachbox_questions_adm_projekts_phase_path(@projekt_phase)

    unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?
      redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase) and return
    end

    survey = mitmachbox_client.surveys.find(@projekt_phase.mitmachbox_survey_id)
    @test_run_version = params[:version] == "current" ? "current" : "draft"
    @test_run_version_ref = survey["#{@test_run_version}_version"]

    if @test_run_version_ref.blank?
      redirect_to questions_tab_path, alert: t("adm.projekts.mitmachbox.errors.not_found") and return
    end

    version = mitmachbox_client.versions.find(survey["id"], @test_run_version_ref["id"])
    @test_run = Mitmachbox::TestRun.new(version["questions"],
                                        answers: test_run_answers,
                                        answered_question_id: params[:answered])
    @test_run_languages = [Mitmachbox::FormLanguage::GERMAN, *Array(version["languages"]).map(&:to_s)]
    @test_run_language_names = { Mitmachbox::FormLanguage::GERMAN => "Deutsch" }.merge(version["language_names"] || {})
    @test_run_ui_texts = version["ui_texts"] || {}
    @test_run_language = Mitmachbox::FormLanguage.resolve(requested: params[:lang], locale: nil,
                                                          languages: version["languages"])

    @back_button_url = questions_tab_path
    questions_crumb = { name: t("adm.projekts.phases.mitmachbox_questions.title"), url: questions_tab_path }
    @breadcrumbs = mitmachbox_breadcrumbs(t(".title")).insert(2, questions_crumb)
  end

  def mitmachbox_deployments
    authorize_phase(:update?)
    @breadcrumbs = mitmachbox_breadcrumbs(t(".title"))

    return unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?

    begin
      @assignments = mitmachbox_fetch_all { |page, per_page| mitmachbox_client.assignments.list(page: page, per_page: per_page) }
      # All org deployments, not just this survey's — the devices table needs to
      # know what each box is currently showing.
      @all_deployments = mitmachbox_fetch_all do |page, per_page|
        mitmachbox_client.deployments.list(page: page, per_page: per_page)
      end
      @deployments = @all_deployments.select do |deployment|
        deployment["survey_id"].to_s == @projekt_phase.mitmachbox_survey_id.to_s
      end
    rescue Mitmachbox::Error => e
      @mitmachbox_error = e
    end
  end

  def mitmachbox_results
    authorize_phase(:update?)
    @breadcrumbs = mitmachbox_breadcrumbs(t(".title"))

    return unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?

    begin
      @results = mitmachbox_client.results.find(@projekt_phase.mitmachbox_survey_id)
    rescue Mitmachbox::Error => e
      @mitmachbox_error = e
    end
  end

  def mitmachbox_results_export
    authorize_phase(:update?)
    csv = mitmachbox_client.results.export_csv(@projekt_phase.mitmachbox_survey_id)

    send_data csv,
      filename: "mitmachbox-ergebnisse-#{@projekt_phase.id}-#{Time.zone.today}.csv",
      type: "text/csv"
  end

  private

    def load_mitmachbox_survey
      return unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?

      begin
        @survey = mitmachbox_client.surveys.find(@projekt_phase.mitmachbox_survey_id)
      rescue Mitmachbox::NotFoundError
        @survey_lost = true
      rescue Mitmachbox::Error => e
        @mitmachbox_error = e
      else
        load_mitmachbox_access_codes
      end
    end

    # Only the codes level shows the block. A failure here stays inside the
    # block so the rest of the Überblick still renders.
    def load_mitmachbox_access_codes
      return unless @survey.dig("project", "duplicate_protection") == "codes"

      @access_codes = mitmachbox_client.access_codes.list(@projekt_phase.mitmachbox_survey_id)
    rescue Mitmachbox::Error => e
      @access_codes_error = e
    end

    # Batches are numbered on the platform; anything else is not one and is
    # answered on the overview as not found, without a request.
    def mitmachbox_access_code_batch_param
      batch = params[:batch].to_s
      return batch if batch.match?(/\A\d+\z/)

      redirect_to mitmachbox_overview_adm_projekts_phase_path(@projekt_phase),
        alert: t("adm.projekts.mitmachbox.errors.not_found")
      nil
    end

    # translations_incomplete lists what is missing by language and German
    # text, looked up in the draft by kind and id (an entry not found there is
    # named by kind and id), as a list for the flash: a heading, at most
    # MITMACHBOX_PUBLISH_MISSING_LIMIT entries and the count of the rest.
    # Without anything to name the plain text stands.
    def mitmachbox_publish_refusal_message(error, survey_id, draft_id)
      plain = mitmachbox_error_message(error)
      return plain unless error.api_code == "translations_incomplete"

      items = mitmachbox_missing_translation_items(error, survey_id, draft_id)
      return plain if items.empty?

      shown = items.first(MITMACHBOX_PUBLISH_MISSING_LIMIT)
      rest = items.size - shown.size
      shown << t("adm.projekts.mitmachbox.survey.publish_missing_more", count: rest) if rest.positive?

      [t("adm.projekts.mitmachbox.survey.publish_missing"), *shown]
    rescue Mitmachbox::Error
      plain
    end

    def mitmachbox_missing_translation_items(error, survey_id, draft_id)
      missing = error.details.is_a?(Hash) ? Array(error.details["missing"]) : []
      return [] if missing.empty?

      detail = mitmachbox_client.versions.find(survey_id, draft_id)
      texts = {}
      Array(detail["questions"]).each do |question|
        texts[["question", question["id"].to_s]] = question["prompt"]
        Array(question["options"]).each { |option| texts[["option", option["id"].to_s]] = option["label"] }
      end

      missing.map do |entry|
        kind = entry["kind"].to_s
        text = texts[[kind, entry["id"].to_s]].to_s
        text = mitmachbox_text_reference(kind, entry["id"]) if text.blank?

        language = detail.dig("language_names", entry["lang"]).presence || entry["lang"].to_s
        t("adm.projekts.mitmachbox.survey.publish_missing_item",
          language: language, text: text.truncate(MITMACHBOX_PUBLISH_MISSING_TEXT_LENGTH))
      end
    end

    # "Frage 12" / "Antwort 40": a question or option named by its id when its
    # German text is not at hand.
    def mitmachbox_text_reference(kind, id)
      label = t("adm.projekts.mitmachbox.languages.text_kinds.#{kind}", default: kind)

      [label, id].compact_blank.join(" ")
    end

    def test_run_answers
      answers = params[:answers]
      return {} unless answers.respond_to?(:to_unsafe_h)

      answers.to_unsafe_h.to_h { |question_id, option_ids| [question_id.to_i, Array(option_ids).map(&:to_i)] }
    end

    def mitmachbox_breadcrumbs(action_title)
      [
        { name: @projekt_phase.projekt.page.title, url: phases_adm_projekts_projekt_path(@projekt_phase.projekt) },
        { name: @projekt_phase.title },
        { name: action_title }
      ]
    end

    def create_mitmachbox_remote_survey
      return unless Mitmachbox.configured?

      Mitmachbox::CreateRemoteSurveyService.call(projekt_phase: @projekt_phase, acting_user: current_user)
    rescue Mitmachbox::Error => e
      Rails.logger.warn("[Mitmachbox] remote survey creation deferred for phase #{@projekt_phase.id}: #{e.message}")
    end
end

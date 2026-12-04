# The languages of a Mitmachbox survey: the choice and order on their own page
# (saving changes the draft, so it forks one) and one subpage per language to translate the questions and
# options by hand, with DeepL or with the Consul AI, and to mark Leichte
# Sprache as checked. The platform keeps the texts and decides what is current.
#
# Text edits, confirming, the machine run and the review act on the working
# version, draft if there is one, otherwise the published version, without
# forking: the platform allows corrections to a published version's
# translations.
class Adm::Projekts::MitmachboxTranslationsController < Adm::Projekts::BaseController
  include Adm::Projekts::MitmachboxErrorHandling
  include Adm::Projekts::MitmachboxWorkingVersion

  # Mirrors SurveyVersion::MAX_LANGUAGES on the platform.
  MAX_LANGUAGES = 4
  STATES = %w[current stale missing].freeze
  # A save refused as a whole for one of these keeps every typed text on the
  # page; the others (foreign project, survey gone, no access) redirect.
  KEEP_TEXTS_ERRORS = [Mitmachbox::ValidationError, Mitmachbox::ConflictError, Mitmachbox::ConnectionError].freeze

  before_action :set_projekt_phase
  before_action :authorize_phase
  before_action :require_remote_survey
  before_action :set_chosen_languages, only: :languages
  before_action :load_working_version
  before_action :ensure_draft!, only: :languages
  before_action :set_language, except: %i[edit_languages languages]
  before_action :refuse_archived, only: :edit_languages

  helper_method :translation_rows, :language_name, :translation_engine, :easy_language_reviewed_at

  # The chosen languages in key order (keys 2 to 5) and the others to add;
  # only showing them forks no draft.
  def edit_languages
    @breadcrumbs = breadcrumbs_for_action(t("adm.projekts.mitmachbox.languages.edit_title"))
  end

  # The languages in the order sent, which is the order of their keys.
  def languages
    mitmachbox_client.versions.update_languages(survey_id, draft_id, @chosen_languages)
    expire_public_survey

    redirect_to questions_tab_path, notice: t("adm.projekts.mitmachbox.survey.settings_saved")
  end

  def show
    @breadcrumbs = breadcrumbs_for_action
  end

  # Saves every text of the page that differs from the text it was shown
  # with, in one bulk call. Texts the platform refuses stay in their fields
  # with their messages (the page is rendered, not redirected), so nothing
  # typed or suggested is lost; the stored ones show their new state.
  def update
    texts = changed_texts

    if texts.empty?
      redirect_to translation_path, notice: t("adm.projekts.mitmachbox.translations.saved", count: 0) and return
    end

    if store_texts(texts)
      redirect_to translation_path, notice: t("adm.projekts.mitmachbox.translations.saved", count: texts.size)
    else
      render_show
    end
  end

  def confirm
    write_translation(confirm: true)

    redirect_to translation_path, notice: t("adm.projekts.mitmachbox.survey.settings_saved")
  end

  # Renders the page itself, not a redirect: the suggestions of texts that
  # were too long or refused would be lost on the way. They are prefilled in
  # the page's one form, so all of them can be corrected and saved at once.
  def machine
    if translation_engine.nil?
      redirect_to translation_path, alert: t("adm.projekts.mitmachbox.translations.manual_only") and return
    end

    run_machine_translation
    render_show
  end

  def easy_language_review
    if request.delete?
      mitmachbox_client.versions.withdraw_easy_language_review(survey_id, working_version_id)
    else
      mitmachbox_client.versions.review_easy_language(survey_id, working_version_id)
    end
    expire_public_survey

    redirect_to translation_path, notice: t("adm.projekts.mitmachbox.survey.settings_saved")
  end

  private

    def set_projekt_phase
      @projekt_phase = ProjektPhase.find(params[:phase_id])
    end

    def authorize_phase
      authorize @projekt_phase, :update?, policy_class: Adm::Projekts::ProjektPhasePolicy
    end

    def require_remote_survey
      unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?
        redirect_to questions_tab_path
      end
    end

    # Runs before the draft fork, so a refused request neither forks nor calls
    # the platform.
    def set_chosen_languages
      @chosen_languages = Array(params[:languages]).map(&:to_s).compact_blank.uniq

      if @chosen_languages.size > MAX_LANGUAGES
        redirect_to questions_tab_path, alert: t("adm.projekts.mitmachbox.languages.too_many")
      end
    end

    def refuse_archived
      redirect_to questions_tab_path if @survey["state"].to_s == "archived" || @working_detail.blank?
    end

    # A language the version does not have (removed meanwhile, an old link,
    # something typed into the address bar) is answered with the questions tab.
    def set_language
      @lang = params[:lang].to_s

      unless Array(@working_detail&.dig("languages")).include?(@lang)
        redirect_to questions_tab_path, alert: t("adm.projekts.mitmachbox.translations.language_not_in_survey")
      end
    end

    def working_version_id
      @working_detail["id"]
    end

    def render_show
      @breadcrumbs = breadcrumbs_for_action
      render :show
    end

    # Ids of the page's version are translated into the working version's.
    def write_translation(**change)
      question_id = remap_question_id!(params[:question_id])
      option_id = remap_option_param

      mitmachbox_client.translations.update(survey_id, working_version_id,
                                            question_id: question_id, lang: @lang, option_id: option_id, **change)
      expire_public_survey
    end

    def remap_option_param
      return if params[:option_id].blank?

      remap_option_id(params[:question_id], params[:option_id]) || raise(StaleReference)
    end

    # The texts of the form that differ from the text each field was shown
    # with, keyed by the working version's "q:<id>" / "o:<id>".
    def changed_texts
      texts = hash_param(:texts)
      originals = hash_param(:originals)

      texts.each_with_object({}) do |(key, text), changed|
        changed[remap_text_key(key)] = text.to_s unless text.to_s == originals[key].to_s
      end
    end

    def hash_param(name)
      value = params[name]
      value.respond_to?(:to_unsafe_h) ? value.to_unsafe_h.to_h { |key, text| [key.to_s, text.to_s] } : {}
    end

    # A key of the page's version as the working version knows it; a question
    # or option without a counterpart there sends the admin back to the tab.
    def remap_text_key(key)
      kind, id = key.to_s.split(":", 2)

      case kind
      when "q" then "q:#{remap_question_id!(id)}"
      when "o" then "o:#{remap_option_id(page_question_id_of_option(id), id) || raise(StaleReference)}"
      else raise StaleReference
      end
    end

    # The question an option of the page belongs to, in the version the page
    # was built from (the working one, or the published one before a fork).
    def page_question_id_of_option(option_id)
      [@working_detail, published_detail].each do |detail|
        question = version_questions(detail).find { |q| find_by_id(Array(q["options"]), option_id) }
        return question["id"] if question
      end

      nil
    end

    # True when every text was stored. Otherwise the refused texts stay as
    # suggestions with their messages for the rendered page.
    def store_texts(texts)
      answer = mitmachbox_client.translations.bulk_update(survey_id, working_version_id, @lang, texts)
      expire_public_survey
      refresh_working_detail(answer)

      failures = Hash(answer["errors"]).to_h { |key, error| [key, platform_message(error)] }
      return true if failures.empty?

      stored = Array(answer["stored"]).size
      @suggestions = texts.slice(*failures.keys)
      @row_errors = failures
      flash.now[:notice] = t("adm.projekts.mitmachbox.translations.saved", count: stored) if stored.positive?
      flash.now[:alert] = failure_list(failures)
      false
    rescue *KEEP_TEXTS_ERRORS => e
      @suggestions = texts
      flash.now[:alert] = mitmachbox_error_message(e)
      false
    end

    def refresh_working_detail(answer)
      @working_detail =
        if answer["version"].present?
          answer["version"]
        else
          mitmachbox_client.versions.find(survey_id, working_version_id)
        end
    end

    def platform_message(error)
      error.is_a?(Hash) ? error["message"].to_s : error.to_s
    end

    def run_machine_translation
      result = Mitmachbox::TranslateVersionTexts.call(detail: @working_detail, lang: @lang)
      stored = []
      failures = result.errors.dup
      @suggestions = result.suggestions.dup

      if result.texts.any?
        answer = mitmachbox_client.translations.bulk_update(survey_id, working_version_id, @lang, result.texts)
        expire_public_survey
        stored = Array(answer["stored"])
        @working_detail = answer["version"] if answer["version"].present?

        Hash(answer["errors"]).each do |key, error|
          failures[key] = platform_message(error)
          @suggestions[key] ||= result.texts[key]
        end
      end

      @row_errors = failures
      flash.now[:notice] = t("adm.projekts.mitmachbox.translations.machine_done", count: stored.size)
      flash.now[:alert] = failure_list(failures) if failures.any?
    rescue Mitmachbox::TranslateVersionTexts::Unavailable
      flash.now[:alert] = t("adm.projekts.mitmachbox.translations.machine_unavailable")
    end

    # A heading and one "<German text>: <message>" entry per text, for the
    # flash's list.
    def failure_list(failures)
      german_texts = german_texts_by_key

      [t("adm.projekts.mitmachbox.translations.failed", count: failures.size),
       *failures.map { |key, message| "#{german_texts[key].presence || text_reference(key)}: #{message}" }]
    end

    def german_texts_by_key
      version_questions(@working_detail).each_with_object({}) do |question, texts|
        texts["q:#{question['id']}"] = question["prompt"].to_s
        Array(question["options"]).each { |option| texts["o:#{option['id']}"] = option["label"].to_s }
      end
    end

    # "Frage 12" / "Antwort 40" for a key whose German text is not at hand.
    def text_reference(key)
      kind, id = key.to_s.split(":", 2)
      kind = { "q" => "question", "o" => "option" }[kind]
      return key.to_s if kind.nil?

      "#{t("adm.projekts.mitmachbox.languages.text_kinds.#{kind}")} #{id}"
    end

    # One row per question, each followed by its options, in survey order.
    def translation_rows
      @translation_rows ||= version_questions(@working_detail).sort_by { |q| q["position"].to_i }.flat_map do |question|
        options = Array(question["options"]).sort_by { |option| option["position"].to_i }

        [translation_row("q", question, question["prompt"], question["prompt_i18n"], question)] +
          options.map { |option| translation_row("o", option, option["label"], option["label_i18n"], question) }
      end
    end

    # stored is the platform's text, the field's original value: the field
    # shows a suggestion or a refused text instead where there is one, which
    # therefore counts as a change when the form is saved.
    def translation_row(kind, record, german, i18n, question)
      key = "#{kind}:#{record['id']}"
      entry = i18n.is_a?(Hash) ? i18n[@lang] : nil
      state = entry.is_a?(Hash) ? entry["state"].to_s : "missing"
      stored = entry.is_a?(Hash) ? entry["text"].to_s : ""

      { key: key, kind: kind == "q" ? "question" : "option",
        question_id: question["id"], option_id: (record["id"] if kind == "o"),
        german: german.to_s, state: state.presence_in(STATES) || "missing",
        stored: stored, text: (@suggestions || {}).fetch(key, stored),
        error: (@row_errors || {})[key] }
    end

    def language_name(code)
      @working_detail.dig("language_names", code).presence ||
        Array(@working_detail["available_languages"]).find { |language| language["code"] == code }&.dig("name") ||
        code
    end

    # nil when the platform sends no date or one that does not parse.
    def easy_language_reviewed_at(review)
      Time.zone.parse(review["reviewed_at"].to_s)
    rescue ArgumentError
      nil
    end

    def translation_engine
      return @translation_engine if defined?(@translation_engine)

      @translation_engine = Mitmachbox::TranslationEngine.for(@lang)
    end

    def expire_public_survey
      Mitmachbox::PublicSurveyService.expire!(@projekt_phase.mitmachbox_survey_id)
    end

    def translation_path
      adm_projekts_phase_mitmachbox_translation_path(@projekt_phase, @lang)
    end

    # A failed page load goes to the questions tab (its GET rescues errors
    # inline); redirecting a GET to itself would loop.
    def mitmachbox_error_redirect_path
      return questions_tab_path if request.get? || @lang.blank?

      translation_path
    end

    def breadcrumbs_for_action(title = nil)
      title ||= t("adm.projekts.mitmachbox.translations.title", language: language_name(@lang))
      [
        { name: @projekt_phase.projekt.page.title, url: phases_adm_projekts_projekt_path(@projekt_phase.projekt) },
        { name: @projekt_phase.title },
        { name: t("adm.projekts.phases.mitmachbox_questions.title"), url: questions_tab_path },
        { name: title }
      ]
    end
end

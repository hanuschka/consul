# The languages of a Mitmachbox survey: the choice (a change to the draft, so
# it forks one) and one subpage per language to translate the questions and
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
  # Entries one flash may name, so it stays far under the cookie limit.
  PUBLISH_MISSING_LIMIT = 10

  before_action :set_projekt_phase
  before_action :authorize_phase
  before_action :require_remote_survey
  before_action :set_chosen_languages, only: :languages
  before_action :load_working_version
  before_action :ensure_draft!, only: :languages
  before_action :set_language, except: :languages

  helper_method :translation_rows, :language_name, :translation_engine

  def languages
    mitmachbox_client.versions.update_languages(survey_id, draft_id, @chosen_languages)
    expire_public_survey

    redirect_to questions_tab_path, notice: t("adm.projekts.mitmachbox.survey.settings_saved")
  end

  def show
    @breadcrumbs = breadcrumbs_for_action
  end

  def update
    write_translation(text: params[:text].to_s)

    redirect_to translation_path, notice: t("adm.projekts.mitmachbox.survey.settings_saved")
  end

  def confirm
    write_translation(confirm: true)

    redirect_to translation_path, notice: t("adm.projekts.mitmachbox.survey.settings_saved")
  end

  # Renders the page itself, not a redirect: the suggestions of texts that
  # were too long or refused would be lost on the way.
  def machine
    if translation_engine.nil?
      redirect_to translation_path, alert: t("adm.projekts.mitmachbox.translations.manual_only") and return
    end

    run_machine_translation
    @breadcrumbs = breadcrumbs_for_action
    render :show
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
          failures[key] = error.is_a?(Hash) ? error["message"].to_s : error.to_s
          @suggestions[key] ||= result.texts[key]
        end
      end

      flash.now[:notice] = t("adm.projekts.mitmachbox.translations.machine_done", count: stored.size)
      flash.now[:alert] = machine_failure_message(failures) if failures.any?
    rescue Mitmachbox::TranslateVersionTexts::Unavailable
      flash.now[:alert] = t("adm.projekts.mitmachbox.translations.machine_unavailable")
    end

    def machine_failure_message(failures)
      german_texts = german_texts_by_key
      lines = failures.map { |key, message| "#{german_texts[key] || key}: #{message}" }

      [t("adm.projekts.mitmachbox.translations.machine_failed", count: failures.size), *lines].join(" ")
    end

    def german_texts_by_key
      version_questions(@working_detail).each_with_object({}) do |question, texts|
        texts["q:#{question['id']}"] = question["prompt"].to_s
        Array(question["options"]).each { |option| texts["o:#{option['id']}"] = option["label"].to_s }
      end
    end

    # One row per question, each followed by its options, in survey order.
    def translation_rows
      @translation_rows ||= version_questions(@working_detail).sort_by { |q| q["position"].to_i }.flat_map do |question|
        options = Array(question["options"]).sort_by { |option| option["position"].to_i }

        [translation_row("q", question, question["prompt"], question["prompt_i18n"], question)] +
          options.map { |option| translation_row("o", option, option["label"], option["label_i18n"], question) }
      end
    end

    def translation_row(kind, record, german, i18n, question)
      key = "#{kind}:#{record['id']}"
      entry = i18n.is_a?(Hash) ? i18n[@lang] : nil
      state = entry.is_a?(Hash) ? entry["state"].to_s : "missing"

      { key: key, kind: kind == "q" ? "question" : "option",
        question_id: question["id"], option_id: (record["id"] if kind == "o"),
        german: german.to_s, state: state.presence_in(STATES) || "missing",
        text: (@suggestions || {}).fetch(key) { entry.is_a?(Hash) ? entry["text"].to_s : "" },
        suggested: (@suggestions || {}).key?(key) }
    end

    def language_name(code)
      @working_detail.dig("language_names", code).presence ||
        Array(@working_detail["available_languages"]).find { |language| language["code"] == code }&.dig("name") ||
        code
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

    def breadcrumbs_for_action
      [
        { name: @projekt_phase.projekt.page.title, url: phases_adm_projekts_projekt_path(@projekt_phase.projekt) },
        { name: @projekt_phase.title },
        { name: t("adm.projekts.phases.mitmachbox_questions.title"), url: questions_tab_path },
        { name: t("adm.projekts.mitmachbox.translations.title", language: language_name(@lang)) }
      ]
    end
end

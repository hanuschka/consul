require "rails_helper"

# Languages of a Mitmachbox survey: the choice on the questions tab, the
# translation subpage per language (by hand, DeepL or the Consul AI), the
# Leichte Sprache review and the list of what is missing when publishing fails.
describe "Adm Mitmachbox translations", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt_phase) { create(:mitmachbox_phase) }

  let(:available_languages) do
    [{ "code" => "ls", "name" => "Leichte Sprache" }, { "code" => "en", "name" => "Englisch" },
     { "code" => "tr", "name" => "Türkisch" }, { "code" => "uk", "name" => "Ukrainisch" },
     { "code" => "ru", "name" => "Russisch" }]
  end
  let(:languages) { %w[ls en] }
  let(:language_names) { { "de" => "Deutsch", "ls" => "Leichte Sprache", "en" => "Englisch" } }
  let(:easy_language_review) { { "reviewed" => false, "outdated" => false } }
  let(:translation_status) do
    { "ls" => { "current" => 0, "stale" => 0, "missing" => 3 },
      "en" => { "current" => 1, "stale" => 1, "missing" => 1 } }
  end

  # Question 1 (en current), option 11 (en stale), option 13 (en missing).
  def detail_with(ids, id:, languages: self.languages)
    question_id, yes_id, no_id = ids
    { "id" => id, "version_number" => 3, "languages" => languages, "language_names" => language_names,
      "available_languages" => available_languages, "translation_status" => translation_status,
      "easy_language_review" => (languages.include?("ls") ? easy_language_review : nil),
      "questions" => [
        { "id" => question_id, "lineage_key" => "L1", "position" => 1, "prompt" => "Nutzen Sie die Bibliothek?",
          "question_type" => "single_choice", "required" => false,
          "prompt_i18n" => { "en" => { "text" => "Do you use the library?", "by" => "edit", "state" => "current" } },
          "options" => [
            { "id" => yes_id, "lineage_key" => "O11", "position" => 1, "label" => "Ja",
              "label_i18n" => { "en" => { "text" => "Yeah", "by" => "edit", "state" => "stale" } } },
            { "id" => no_id, "lineage_key" => "O13", "position" => 2, "label" => "Nein", "label_i18n" => {} }
          ] }
      ] }
  end

  let(:published_detail) { detail_with([1, 11, 13], id: 29) }
  let(:draft_detail) { detail_with([2, 21, 23], id: 30) }
  let(:published_survey) do
    { "id" => 7, "title" => "Umfrage", "state" => "open", "responses_count" => 3,
      "draft_version" => nil, "current_version" => { "id" => 29, "version_number" => 3 },
      "current_version_id" => 29 }
  end
  let(:survey_with_draft) { published_survey.merge("draft_version" => { "id" => 30, "version_number" => 4 }) }
  let(:survey) { published_survey }

  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys) }
  let(:versions) do
    instance_double(Mitmachbox::Resources::Versions,
                    update_languages: {}, review_easy_language: {}, withdraw_easy_language_review: {})
  end
  let(:translations) { instance_double(Mitmachbox::Resources::Translations, update: {}, bulk_update: {}) }
  let(:client) { instance_double(Mitmachbox::Client, surveys: surveys, versions: versions, translations: translations) }

  let(:questions_tab) { mitmachbox_questions_adm_projekts_phase_path(projekt_phase) }
  let(:engine) { nil }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    allow(Mitmachbox::PublicSurveyService).to receive(:expire!)
    allow(Mitmachbox::TranslationEngine).to receive(:for).and_return(engine)
    allow(surveys).to receive(:find).and_return(survey)
    allow(versions).to receive(:find).with(7, 29) { published_detail }
    allow(versions).to receive(:find).with(7, 30) { draft_detail }
    allow(versions).to receive(:create).with(7) { draft_detail }
    login_as(admin)
  end

  def t_lang(key, **options)
    I18n.t("adm.projekts.mitmachbox.languages.#{key}", locale: :de, **options)
  end

  def t_tr(key, **options)
    I18n.t("adm.projekts.mitmachbox.translations.#{key}", locale: :de, **options)
  end

  def t_err(key)
    I18n.t("adm.projekts.mitmachbox.errors.#{key}", locale: :de)
  end

  def page
    Capybara.string(response.body)
  end

  def translation_path(lang)
    adm_projekts_phase_mitmachbox_translation_path(projekt_phase, lang)
  end

  def row(key)
    page.find("tr[data-translation-key='#{key}']")
  end

  def platform_error(code, klass: Mitmachbox::ValidationError, message: "platform text", **extra)
    klass.new(api_code: code, api_message: message, http_status: 422, **extra)
  end

  def edit_languages_path
    edit_languages_adm_projekts_phase_mitmachbox_translations_path(projekt_phase)
  end

  def languages_path
    languages_adm_projekts_phase_mitmachbox_translations_path(projekt_phase)
  end

  describe "languages section on the questions tab" do
    def language_row(code)
      page.find("tr[data-language='#{code}']")
    end

    it "shows one row per language with its key, the state of its texts and a link to its subpage" do
      get questions_tab

      expect(page).to have_css("h2, h3", text: t_lang("title"))
      expect(page).to have_text(t_lang("hint"))
      expect(page.all("tr[data-language]").map { |row| row["data-language"] }).to eq(%w[de ls en])
      expect(language_row("de")).to have_css(".mmb-language-key", text: "1")
      expect(language_row("de")).to have_text(t_lang("original"))
      expect(language_row("de")).not_to have_link
      expect(language_row("ls")).to have_css(".mmb-language-key", text: "2")
      expect(language_row("ls")).to have_text(t_lang("missing", count: 3))
      expect(language_row("ls")).to have_link(t_lang("edit"), href: translation_path("ls"))
      expect(language_row("en")).to have_css(".mmb-language-key", text: "3")
      expect(language_row("en")).to have_text(t_lang("missing", count: 1))
      expect(language_row("en")).to have_text(t_lang("stale", count: 1))
      expect(language_row("en")).to have_link(t_lang("edit"), href: translation_path("en"))
    end

    it "says when every text of a language is current and when Leichte Sprache is reviewed" do
      translation_status["en"] = { "current" => 3, "stale" => 0, "missing" => 0 }
      easy_language_review["reviewed"] = true
      get questions_tab

      expect(language_row("en")).to have_text(t_lang("all_current"))
      expect(language_row("ls")).to have_css(".kern-badge", text: t_lang("reviewed"))
      expect(language_row("en")).not_to have_text(t_lang("reviewed"))
    end

    it "leads to its own page to change the languages instead of a choice on the tab" do
      get questions_tab

      expect(page).to have_link(t_lang("change"), href: edit_languages_path)
      expect(page).not_to have_css("input[type=checkbox][name='languages[]']")
      expect(page).not_to have_css("form[action='#{languages_path}']")
    end
  end

  describe "GET edit_languages" do
    def chosen_rows
      page.all("[data-adm--mitmachbox-languages-target='chosen'] tr")
    end

    def available_rows
      page.all("[data-adm--mitmachbox-languages-target='available'] tr")
    end

    it "lists the chosen languages in key order, each sent in that order, and the others to add" do
      get edit_languages_path

      form = page.find("form[action='#{languages_path}']")
      expect(form).to have_css("input[name='_method'][value='patch']", visible: :all)
      expect(page).to have_text(t_lang("hint"))
      expect(chosen_rows.map { |row| row["data-code"] }).to eq(%w[ls en])
      expect(chosen_rows.map { |row| row.find(".mmb-language-key").text }).to eq(%w[2 3])
      expect(form.all("input[name='languages[]']:not([disabled])", visible: :all).map(&:value))
        .to eq(["", "ls", "en"])
      expect(available_rows.map { |row| row["data-code"] }).to eq(%w[tr uk ru])
      expect(available_rows.first).to have_css("input[name='languages[]'][disabled]", visible: :all)
      expect(form).to have_css("button[type=submit]", text: t_lang("save"))
      expect(page).to have_link(t_lang("cancel"), href: questions_tab)
    end

    it "offers moving only where it goes, removing on every chosen language, adding on the others" do
      get edit_languages_path

      first, last = chosen_rows.to_a
      expect(first).to have_button(t_lang("move_up", language: "Leichte Sprache"), disabled: true)
      expect(first).to have_button(t_lang("move_down", language: "Leichte Sprache"), disabled: false)
      expect(last).to have_button(t_lang("move_down", language: "Englisch"), disabled: true)
      expect(last).to have_button(t_lang("remove", language: "Englisch"))
      expect(available_rows.first).to have_button(t_lang("add", language: "Türkisch"), disabled: false)
    end

    context "with four languages chosen" do
      let(:languages) { %w[ls en tr uk] }

      it "offers no adding and says why" do
        get edit_languages_path

        expect(available_rows.map { |row| row["data-code"] }).to eq(%w[ru])
        expect(available_rows.first).to have_button(t_lang("add", language: "Russisch"), disabled: true)
        expect(page).to have_text(t_lang("full"))
      end
    end

    it "says that saving opens a draft when only a published version exists, without forking one" do
      get edit_languages_path

      expect(page).to have_text(t_lang("new_draft"))
      expect(versions).not_to have_received(:create)
    end

    context "with a draft" do
      let(:survey) { survey_with_draft }

      it "lists the draft's languages and says nothing about a new draft" do
        get edit_languages_path

        expect(chosen_rows.map { |row| row["data-code"] }).to eq(%w[ls en])
        expect(page).not_to have_text(t_lang("new_draft"))
      end
    end

    it "sends an archived survey back to the questions tab" do
      survey["state"] = "archived"
      get edit_languages_path

      expect(response).to redirect_to(questions_tab)
    end
  end

  describe "PATCH languages" do
    def choose_languages(*codes)
      patch languages_adm_projekts_phase_mitmachbox_translations_path(projekt_phase), params: { languages: codes }
    end

    it "forks a draft when only a published version exists, then sets the languages on the draft" do
      choose_languages("ls", "en")

      expect(versions).to have_received(:create).with(7)
      expect(versions).to have_received(:update_languages).with(7, 30, %w[ls en])
      expect(Mitmachbox::PublicSurveyService).to have_received(:expire!).with(projekt_phase.mitmachbox_survey_id)
      expect(response).to redirect_to(questions_tab)
    end

    it "reuses an existing draft" do
      allow(surveys).to receive(:find).and_return(survey_with_draft)

      choose_languages("en")

      expect(versions).not_to have_received(:create)
      expect(versions).to have_received(:update_languages).with(7, 30, %w[en])
    end

    it "ignores blanks, so that nothing chosen removes all languages" do
      choose_languages("")

      expect(versions).to have_received(:update_languages).with(7, 30, [])
    end

    it "refuses more than four languages without any API call" do
      choose_languages("ls", "en", "tr", "uk", "ru")

      expect(versions).not_to have_received(:create)
      expect(versions).not_to have_received(:update_languages)
      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq t_lang("too_many")
    end

    it "shows the platform's text when the platform refuses" do
      allow(versions).to receive(:update_languages).and_raise(platform_error("translation_running"))

      choose_languages("en")

      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq t_err("translation_running")
    end
  end

  describe "GET show" do
    it "lists every question and option with the German text, an input and the state" do
      get translation_path("en")

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_tr("title", language: "Englisch"))
      expect(page).to have_text(t_tr("col_german"))
      expect(page).to have_text(t_tr("col_state"))

      expect(row("q:1")).to have_text("Nutzen Sie die Bibliothek?")
      expect(row("q:1")).to have_field("texts[q:1]", with: "Do you use the library?")
      expect(row("q:1")).to have_text(t_tr("states.current"))
      expect(row("o:11")).to have_text("Ja")
      expect(row("o:11")).to have_field("texts[o:11]", with: "Yeah")
      expect(row("o:11")).to have_text(t_tr("states.stale"))
      expect(row("o:13")).to have_text("Nein")
      expect(row("o:13")).to have_field("texts[o:13]", with: "")
      expect(row("o:13")).to have_text(t_tr("states.missing"))
    end

    it "puts all texts into one form with one save button and the stored text beside each field" do
      get translation_path("en")

      forms = page.all("form").select { |form| form.has_css?("[name^='texts[']") }
      expect(forms.size).to eq 1
      expect(forms.first["action"]).to eq translation_path("en")
      expect(forms.first["data-turbo"]).to eq "false"
      expect(forms.first).to have_css("input[name='_method'][value='patch']", visible: :all)
      expect(forms.first.all("input[name^='texts['], textarea[name^='texts[']").size).to eq 3
      expect(forms.first).to have_css("button", text: t_tr("save_all"))
      expect(page).to have_css("button", text: t_tr("save_all"), count: 1)
      expect(row("o:11").find("input[name='originals[o:11]']", visible: :all).value).to eq "Yeah"
      expect(row("o:13").find("input[name='originals[o:13]']", visible: :all).value).to eq ""
    end

    it "groups the options under their question: numbered, indented, a growing field for the question" do
      get translation_path("en")

      expect(row("q:1")).to have_css("textarea[name='texts[q:1]']")
      expect(row("q:1")).to have_css(".mmb-translation-number", text: "1")
      expect(row("q:1")[:class]).to include("mmb-translation-question")
      expect(row("o:11")).to have_css("input[name='texts[o:11]']")
      expect(row("o:11")[:class]).to include("mmb-translation-option")
      expect(row("o:11")).to have_css(".mmb-translation-number", text: "1")
      expect(row("o:13")).to have_css(".mmb-translation-number", text: "2")
      expect(page).not_to have_css("th[style]")
    end

    it "offers the confirm button on a stale row only, as its own form outside the table" do
      get translation_path("en")

      expect(row("o:11")).to have_css("button", text: t_tr("confirm"))
      expect(row("q:1")).not_to have_css("button", text: t_tr("confirm"))
      expect(row("o:13")).not_to have_css("button", text: t_tr("confirm"))

      button = row("o:11").find("button", text: t_tr("confirm"))
      confirm_form = page.find("form##{button['form']}", visible: :all)
      expect(confirm_form["action"]).to eq confirm_adm_projekts_phase_mitmachbox_translation_path(projekt_phase, "en")
      expect(confirm_form.find("input[name='question_id']", visible: :all).value).to eq "1"
      expect(confirm_form.find("input[name='option_id']", visible: :all).value).to eq "11"
      expect(page).not_to have_css("form form")
    end

    it "redirects to the questions tab for a language the version does not have" do
      get translation_path("tr")

      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq t_tr("language_not_in_survey")
    end

    it "redirects when the survey has no version at all" do
      allow(surveys).to receive(:find).and_return(published_survey.merge("current_version" => nil))

      get translation_path("en")

      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq t_tr("language_not_in_survey")
    end

    it "shows the draft's texts when a draft exists" do
      allow(surveys).to receive(:find).and_return(survey_with_draft)

      get translation_path("en")

      expect(page).to have_css("tr[data-translation-key='q:2']")
    end

    it "redirects to the questions tab, not to itself, when the platform is down" do
      allow(surveys).to receive(:find).and_raise(Mitmachbox::ConnectionError.new)

      get translation_path("en")

      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq t_err("connection")
    end
  end

  describe "PATCH update (all changed texts of one language)" do
    let(:page_texts) { { "q:1" => "Do you use the library?", "o:11" => "Yeah", "o:13" => "" } }
    let(:bulk_answer) { { "stored" => %w[q:1 o:13], "errors" => {} } }

    before { allow(translations).to receive(:bulk_update).and_return(bulk_answer) }

    def save_all(lang = "en", texts:, originals: page_texts)
      patch translation_path(lang), params: { texts: texts, originals: originals }
    end

    it "sends only the changed texts in one bulk call on the working version, without forking" do
      save_all(texts: page_texts.merge("q:1" => "Do you visit the library?", "o:13" => "No"))

      expect(versions).not_to have_received(:create)
      expect(translations).to have_received(:bulk_update).once
        .with(7, 29, "en", { "q:1" => "Do you visit the library?", "o:13" => "No" })
      expect(translations).not_to have_received(:update)
      expect(Mitmachbox::PublicSurveyService).to have_received(:expire!).with(projekt_phase.mitmachbox_survey_id)
      expect(response).to redirect_to(translation_path("en"))
      expect(flash[:notice]).to eq t_tr("saved", count: 2)
    end

    it "calls the platform not at all when nothing changed" do
      save_all(texts: page_texts)

      expect(translations).not_to have_received(:bulk_update)
      expect(response).to redirect_to(translation_path("en"))
      expect(flash[:notice]).to eq t_tr("saved", count: 0)
    end

    context "when a colleague forked a draft after the page was loaded" do
      let(:survey) { survey_with_draft }

      it "sends the keys of the working version's question and option" do
        save_all(texts: page_texts.merge("q:1" => "Do you visit the library?", "o:11" => "Yes"))

        expect(versions).not_to have_received(:create)
        expect(translations).to have_received(:bulk_update)
          .with(7, 30, "en", { "q:2" => "Do you visit the library?", "o:21" => "Yes" })
      end

      it "sends the user back to the questions tab when the question is gone" do
        draft_detail["questions"].first["lineage_key"] = "L9"

        save_all(texts: page_texts.merge("q:1" => "Yes"))

        expect(translations).not_to have_received(:bulk_update)
        expect(response).to redirect_to(questions_tab)
        expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.not_found")
      end
    end

    it "redirects for a language the version does not have, without an API call" do
      save_all("tr", texts: { "q:1" => "Evet" }, originals: { "q:1" => "" })

      expect(translations).not_to have_received(:bulk_update)
      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq t_tr("language_not_in_survey")
    end

    context "when the platform refuses some texts" do
      let(:typed) { "Do you use the library? →" }
      let(:updated_detail) do
        detail_with([1, 11, 13], id: 29).tap do |detail|
          detail["questions"][0]["options"][1]["label_i18n"] = { "en" => { "text" => "No", "by" => "edit", "state" => "current" } }
        end
      end
      let(:bulk_answer) do
        { "stored" => %w[o:13], "version" => updated_detail,
          "errors" => { "q:1" => { "code" => "invalid_character", "message" => "Enthält ein Zeichen, das die Box nicht zeigt." } } }
      end

      before { save_all(texts: page_texts.merge("q:1" => typed, "o:13" => "No")) }

      it "renders the page with the refused text kept in its field and its message listed" do
        expect(response).to have_http_status(:ok)
        expect(row("q:1")).to have_field("texts[q:1]", with: typed)
        expect(row("q:1")).to have_text("Enthält ein Zeichen, das die Box nicht zeigt.")
        expect(page).to have_css(".kern-flash--danger .kern-flash__heading", text: t_tr("failed", count: 1))
        expect(page.all(".kern-flash--danger li").map(&:text))
          .to eq ["Nutzen Sie die Bibliothek?: Enthält ein Zeichen, das die Box nicht zeigt."]
        expect(page).to have_text(t_tr("saved", count: 1))
      end

      it "shows the stored texts with the platform's new state and keeps the refused one changed" do
        expect(row("o:13")).to have_field("texts[o:13]", with: "No")
        expect(row("o:13")).to have_text(t_tr("states.current"))
        expect(row("o:13").find("input[name='originals[o:13]']", visible: :all).value).to eq "No"
        expect(row("q:1").find("input[name='originals[q:1]']", visible: :all).value).to eq "Do you use the library?"
      end
    end

    it "keeps every typed text when the platform refuses the whole call" do
      allow(translations).to receive(:bulk_update).and_raise(platform_error("translation_running"))

      save_all(texts: page_texts.merge("q:1" => "Do you visit the library?", "o:13" => "No"))

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_err("translation_running"))
      expect(row("q:1")).to have_field("texts[q:1]", with: "Do you visit the library?")
      expect(row("o:13")).to have_field("texts[o:13]", with: "No")
    end

    it "goes back to the page with the platform's text when the survey belongs elsewhere" do
      allow(translations).to receive(:bulk_update)
        .and_raise(platform_error("foreign_project", klass: Mitmachbox::ForbiddenError))

      save_all(texts: page_texts.merge("o:13" => "No"))

      expect(response).to redirect_to(translation_path("en"))
      expect(flash[:alert]).to eq t_err("foreign_project")
    end
  end

  describe "PATCH confirm" do
    it "marks the text as current" do
      patch confirm_adm_projekts_phase_mitmachbox_translation_path(projekt_phase, "en"),
            params: { question_id: 1, option_id: 11 }

      expect(versions).not_to have_received(:create)
      expect(translations).to have_received(:update)
        .with(7, 29, question_id: 1, lang: "en", confirm: true, option_id: 11)
      expect(Mitmachbox::PublicSurveyService).to have_received(:expire!).with(projekt_phase.mitmachbox_survey_id)
      expect(response).to redirect_to(translation_path("en"))
    end
  end

  describe "POST machine" do
    let(:engine) { :deepl }
    let(:result) do
      Mitmachbox::TranslateVersionTexts::Result.new(
        { "o:11" => "Yes", "o:13" => "No" }, { "q:1" => "Do you visit the library regularly" },
        { "q:1" => "Zu lang für die Box, bitte kürzen." }
      )
    end
    let(:updated_detail) do
      detail_with([1, 11, 13], id: 29).tap do |detail|
        detail["questions"][0]["options"][0]["label_i18n"] = { "en" => { "text" => "Yes", "by" => "edit", "state" => "current" } }
      end
    end
    let(:bulk_answer) do
      { "stored" => %w[o:11], "version" => updated_detail,
        "errors" => { "o:13" => { "code" => "invalid_character", "message" => "Enthält ein Zeichen, das die Box nicht zeigt." } } }
    end

    before do
      allow(Mitmachbox::TranslateVersionTexts).to receive(:call).and_return(result)
      allow(translations).to receive(:bulk_update).and_return(bulk_answer)
    end

    def run_machine(lang = "en")
      post machine_adm_projekts_phase_mitmachbox_translation_path(projekt_phase, lang)
    end

    it "sends all texts in one bulk call on the working version, without forking" do
      run_machine

      expect(Mitmachbox::TranslateVersionTexts).to have_received(:call).with(detail: published_detail, lang: "en")
      expect(translations).to have_received(:bulk_update).once
        .with(7, 29, "en", { "o:11" => "Yes", "o:13" => "No" })
      expect(versions).not_to have_received(:create)
      expect(Mitmachbox::PublicSurveyService).to have_received(:expire!).with(projekt_phase.mitmachbox_survey_id)
    end

    it "renders the page itself with the done count and every failure" do
      run_machine

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_tr("machine_done", count: 1))
      expect(page).to have_css(".kern-flash--danger .kern-flash__heading", text: t_tr("failed", count: 2))
      expect(page.all(".kern-flash--danger li").map(&:text)).to eq [
        "Nutzen Sie die Bibliothek?: Zu lang für die Box, bitte kürzen.",
        "Nein: Enthält ein Zeichen, das die Box nicht zeigt."
      ]
    end

    it "names a failed text it cannot find by kind and id" do
      allow(Mitmachbox::TranslateVersionTexts).to receive(:call).and_return(
        Mitmachbox::TranslateVersionTexts::Result.new({}, {}, { "o:999" => "Fehlt." })
      )

      run_machine

      expect(page.all(".kern-flash--danger li").map(&:text)).to eq ["Antwort 999: Fehlt."]
    end

    it "shows the stored texts with the platform's new state" do
      run_machine

      expect(row("o:11")).to have_field("texts[o:11]", with: "Yes")
      expect(row("o:11")).to have_text(t_tr("states.current"))
    end

    it "prefills the fields of failed texts with the suggestion or the refused text, inside the one form" do
      run_machine

      expect(row("q:1")).to have_field("texts[q:1]", with: "Do you visit the library regularly")
      expect(row("o:13")).to have_field("texts[o:13]", with: "No")
      expect(row("q:1")).to have_text("Zu lang für die Box, bitte kürzen.")
      expect(row("q:1").find("input[name='originals[q:1]']", visible: :all).value).to eq "Do you use the library?"
      expect(row("o:13").find("input[name='originals[o:13]']", visible: :all).value).to eq ""
      expect(page).to have_css("button", text: t_tr("save_all"), count: 1)
    end

    it "does not call the platform when there is nothing to store" do
      allow(Mitmachbox::TranslateVersionTexts).to receive(:call)
        .and_return(Mitmachbox::TranslateVersionTexts::Result.new({}, {}, {}))

      run_machine

      expect(translations).not_to have_received(:bulk_update)
      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_tr("machine_done", count: 0))
    end

    it "says the engine is unavailable and still renders the page" do
      allow(Mitmachbox::TranslateVersionTexts).to receive(:call)
        .and_raise(Mitmachbox::TranslateVersionTexts::Unavailable)

      run_machine

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_tr("machine_unavailable"))
      expect(translations).not_to have_received(:bulk_update)
    end

    it "shows the foreign_project text when the platform refuses the bulk call" do
      allow(translations).to receive(:bulk_update)
        .and_raise(platform_error("foreign_project", klass: Mitmachbox::ForbiddenError))

      run_machine

      expect(response).to redirect_to(translation_path("en"))
      expect(flash[:alert]).to eq t_err("foreign_project")
    end

    context "without any engine" do
      let(:engine) { nil }

      it "offers no machine button but says to enter the texts by hand" do
        get translation_path("en")

        expect(page).not_to have_css("button", text: t_tr("machine_deepl"))
        expect(page).not_to have_css("button", text: t_tr("machine_ai"))
        expect(page).not_to have_css("button", text: t_tr("machine_easy"))
        expect(page).to have_text(t_tr("manual_only"))
      end

      it "refuses a machine run" do
        run_machine

        expect(Mitmachbox::TranslateVersionTexts).not_to have_received(:call)
        expect(response).to redirect_to(translation_path("en"))
        expect(flash[:alert]).to eq t_tr("manual_only")
      end
    end

    it "offers the DeepL button when DeepL translates, in a form Turbo leaves alone (the answer is a page)" do
      get translation_path("en")

      expect(page).to have_css("button", text: t_tr("machine_deepl"))
      expect(page).to have_text(t_tr("machine_hint", service: "DeepL"))
      machine_path = machine_adm_projekts_phase_mitmachbox_translation_path(projekt_phase, "en")
      expect(page.find("form[action='#{machine_path}']")["data-turbo"]).to eq "false"
    end

    context "with the Consul AI" do
      let(:engine) { :ai }

      it "offers the AI button and names the service the texts go to" do
        allow(Mitmachbox::AiProviderLabel).to receive(:call).and_return("Mistral AI")

        get translation_path("en")

        expect(page).to have_css("button", text: t_tr("machine_ai"))
        expect(page).to have_text(t_tr("machine_hint", service: "Mistral AI"))
        expect(page).not_to have_css("button", text: t_tr("machine_deepl"))
      end

      it "offers the Leichte Sprache button on that language" do
        get translation_path("ls")

        expect(page).to have_css("button", text: t_tr("machine_easy"))
        expect(page).not_to have_css("button", text: t_tr("machine_ai"))
      end
    end
  end

  describe "Leichte Sprache review" do
    let(:review_path) { easy_language_review_adm_projekts_phase_mitmachbox_translation_path(projekt_phase, "ls") }

    it "shows the review section with its hint on the Leichte Sprache page" do
      get translation_path("ls")

      expect(page).to have_text(t_tr("easy_title"))
      expect(page).to have_text(t_tr("easy_hint"))
      expect(page).not_to have_css(".kern-alert")
      expect(page).to have_css("form[action='#{review_path}']")
      expect(page).not_to have_text(t_tr("easy_outdated"))
    end

    it "does not show the review section on other languages" do
      get translation_path("en")

      expect(page).not_to have_text(t_tr("easy_hint"))
    end

    it "says the review no longer holds when the platform reports it outdated" do
      easy_language_review["outdated"] = true

      get translation_path("ls")

      expect(page).to have_text(t_tr("easy_outdated"))
    end

    it "shows that the texts are reviewed" do
      easy_language_review.merge!("reviewed" => true, "reviewed_at" => "2026-11-09T10:00:00Z")

      get translation_path("ls")

      expect(page).to have_text(t_tr("easy_reviewed"))
      expect(page).to have_text("09.11.2026")
    end

    it "shows the review without a date when the platform's date does not parse" do
      easy_language_review.merge!("reviewed" => true, "reviewed_at" => "not a date")

      get translation_path("ls")

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(t_tr("easy_reviewed"))
      expect(page).not_to have_text("not a date")
    end

    it "marks the texts as reviewed on the working version" do
      post review_path

      expect(versions).to have_received(:review_easy_language).with(7, 29)
      expect(Mitmachbox::PublicSurveyService).to have_received(:expire!).with(projekt_phase.mitmachbox_survey_id)
      expect(response).to redirect_to(translation_path("ls"))
    end

    it "withdraws the review" do
      delete review_path

      expect(versions).to have_received(:withdraw_easy_language_review).with(7, 29)
      expect(response).to redirect_to(translation_path("ls"))
    end

    it "shows the platform's message when the review is refused" do
      allow(versions).to receive(:review_easy_language)
        .and_raise(platform_error("easy_language_incomplete", message: "Es fehlen noch Texte."))

      post review_path

      expect(response).to redirect_to(translation_path("ls"))
      expect(flash[:alert]).to include("Es fehlen noch Texte.")
    end
  end

  describe "publishing with missing translations" do
    let(:survey) { survey_with_draft }
    let(:publish_path) { mitmachbox_publish_draft_adm_projekts_phase_path(projekt_phase) }

    def refuse_publish(missing)
      allow(versions).to receive(:publish).with(7, 30).and_raise(
        platform_error("translations_incomplete", details: { "missing" => missing })
      )
    end

    def missing_item(language, text)
      I18n.t("adm.projekts.mitmachbox.survey.publish_missing_item", language: language, text: text, locale: :de)
    end

    it "lists what is missing by language and German text, as a heading and one entry each" do
      refuse_publish([{ "lang" => "en", "kind" => "option", "id" => 23 },
                      { "lang" => "ls", "kind" => "question", "id" => 2 }])

      post publish_path

      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq [
        I18n.t("adm.projekts.mitmachbox.survey.publish_missing", locale: :de),
        missing_item("Englisch", "Nein"),
        missing_item("Leichte Sprache", "Nutzen Sie die Bibliothek?")
      ]
    end

    it "names an entry it cannot find by language, kind and id instead of dropping it" do
      refuse_publish([{ "lang" => "en", "kind" => "option", "id" => 999 },
                      { "lang" => "ls", "kind" => "question", "id" => 998 }])

      post publish_path

      expect(flash[:alert]).to eq [
        I18n.t("adm.projekts.mitmachbox.survey.publish_missing", locale: :de),
        missing_item("Englisch", "Antwort 999"),
        missing_item("Leichte Sprache", "Frage 998")
      ]
    end

    it "shows at most ten entries and counts the rest, unnamed ones included" do
      refuse_publish([{ "lang" => "en", "kind" => "option", "id" => 23 }] +
                     (1..11).map { |id| { "lang" => "en", "kind" => "option", "id" => 900 + id } })

      post publish_path

      expect(flash[:alert].size).to eq 12
      expect(flash[:alert][1]).to eq missing_item("Englisch", "Nein")
      expect(flash[:alert].last).to eq I18n.t("adm.projekts.mitmachbox.survey.publish_missing_more", count: 2, locale: :de)
    end

    it "falls back to the plain text when the platform names nothing" do
      refuse_publish([])

      post publish_path

      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq t_err("translations_incomplete")
    end

    it "shows the Leichte Sprache text when the review is missing" do
      allow(versions).to receive(:publish).and_raise(platform_error("easy_language_unreviewed"))

      post publish_path

      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq t_err("easy_language_unreviewed")
    end
  end

  describe "without the right to update the phase" do
    let(:user) { create(:user) }

    before { login_as(user) }

    {
      "show" => -> { get translation_path("en") },
      "update" => lambda {
        patch translation_path("en"), params: { texts: { "q:1" => "x" }, originals: { "q:1" => "" } }
      },
      "confirm" => lambda {
        patch confirm_adm_projekts_phase_mitmachbox_translation_path(projekt_phase, "en"), params: { question_id: 1 }
      },
      "machine" => -> { post machine_adm_projekts_phase_mitmachbox_translation_path(projekt_phase, "en") },
      "review" => lambda {
        post easy_language_review_adm_projekts_phase_mitmachbox_translation_path(projekt_phase, "ls")
      },
      "withdraw" => lambda {
        delete easy_language_review_adm_projekts_phase_mitmachbox_translation_path(projekt_phase, "ls")
      },
      "languages" => lambda {
        patch languages_adm_projekts_phase_mitmachbox_translations_path(projekt_phase), params: { languages: ["en"] }
      },
      "edit_languages" => -> { get edit_languages_path }
    }.each do |name, request|
      it "refuses #{name} the way the other phase actions do" do
        instance_exec(&request)

        expect(response).to redirect_to(root_path)
        expect(flash[:alert]).to eq I18n.t("adm.not_authorized")
        expect(translations).not_to have_received(:update)
        expect(translations).not_to have_received(:bulk_update)
        expect(versions).not_to have_received(:update_languages)
        expect(versions).not_to have_received(:review_easy_language)
        expect(versions).not_to have_received(:withdraw_easy_language_review)
      end
    end
  end
end

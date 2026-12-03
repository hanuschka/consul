require "rails_helper"

# Free-text option and random order in the question editor: the flags travel to
# the platform on the silent draft fork, and the platform's conflicts read as
# German messages on the questions tab.
describe "Adm Mitmachbox editor flags", type: :request do
  let(:admin) { create(:administrator).user }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:questions) do
    [
      { "id" => 1, "lineage_key" => "L1", "position" => 1, "prompt" => "Nutzen Sie die Bibliothek?",
        "question_type" => "single_choice", "required" => false, "random_position" => true,
        "random_options" => true,
        "options" => [{ "id" => 11, "lineage_key" => "O11", "position" => 1, "label" => "Ja",
                        "open_answer" => false },
                      { "id" => 12, "lineage_key" => "O12", "position" => 2, "label" => "Sonstiges",
                        "open_answer" => true }] },
      { "id" => 2, "lineage_key" => "L2", "position" => 2, "prompt" => "Wie zufrieden sind Sie?",
        "question_type" => "rating", "required" => false,
        "options" => [{ "id" => 21, "lineage_key" => "O21", "position" => 1, "label" => "Gut", "value" => 5 }] },
      { "id" => 3, "lineage_key" => "L3", "position" => 3, "prompt" => "Wie alt sind Sie?",
        "question_type" => "single_choice", "required" => false, "demographic" => true,
        "options" => [{ "id" => 31, "lineage_key" => "O31", "position" => 1, "label" => "Unter 30" }] },
      { "id" => 4, "lineage_key" => "L4", "position" => 4, "prompt" => "Kommen Sie wieder?",
        "question_type" => "multiple_choice", "required" => false,
        "options" => [{ "id" => 41, "lineage_key" => "O41", "position" => 1, "label" => "Ja" }] }
    ]
  end
  let(:survey) do
    { "id" => 7, "title" => "Umfrage", "state" => "draft", "responses_count" => 0,
      "draft_version" => { "id" => 30, "version_number" => 1 }, "current_version" => nil,
      "current_version_id" => nil }
  end

  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys, find: survey) }
  let(:versions) do
    instance_double(Mitmachbox::Resources::Versions, find: { "id" => 30, "questions" => questions })
  end
  let(:questions_resource) { instance_double(Mitmachbox::Resources::Questions, create: {}, update: {}) }
  let(:options_resource) { instance_double(Mitmachbox::Resources::Options, create: {}, update: {}) }
  let(:client) do
    instance_double(Mitmachbox::Client, surveys: surveys, versions: versions,
                                        questions: questions_resource, options: options_resource)
  end
  let(:questions_tab) { mitmachbox_questions_adm_projekts_phase_path(projekt_phase) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def question_params(**extra)
    { question: { prompt: "Neue Frage", question_type: "single_choice", required: "0" }.merge(extra) }
  end

  def option_params(**extra)
    { option: { label: "Sonstiges" }.merge(extra) }
  end

  def question_path(id)
    adm_projekts_phase_mitmachbox_question_path(projekt_phase, id)
  end

  def option_path(question_id, option_id)
    adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, question_id, option_id)
  end

  def options_path(question_id)
    adm_projekts_phase_mitmachbox_question_mitmachbox_options_path(projekt_phase, question_id)
  end

  def page_for(path)
    get path
    Capybara.string(response.body)
  end

  def label_for(key)
    I18n.t("adm.projekts.mitmachbox.#{key}")
  end

  describe "random order on a question" do
    it "sends both flags when updating" do
      patch question_path(1), params: question_params(random_position: "1", random_options: "1")

      expect(questions_resource).to have_received(:update)
        .with(7, 30, 1, hash_including(random_position: true, random_options: true))
    end

    it "sends both flags when creating" do
      post adm_projekts_phase_mitmachbox_questions_path(projekt_phase),
           params: question_params(random_position: "1", random_options: "0")

      expect(questions_resource).to have_received(:create)
        .with(7, 30, hash_including(random_position: true, random_options: false))
    end

    it "clears a flag that is unticked" do
      patch question_path(1), params: question_params(random_position: "0", random_options: "0")

      expect(questions_resource).to have_received(:update)
        .with(7, 30, 1, hash_including(random_position: false, random_options: false))
    end

    it "never turns on random answers for a rating" do
      patch question_path(1), params: question_params(question_type: "rating", random_options: "1")

      expect(questions_resource).to have_received(:update)
        .with(7, 30, 1, hash_including(random_options: false))
    end

    it "leaves the position of a demographic question alone" do
      patch question_path(3), params: question_params(random_position: "1")

      expect(questions_resource).to have_received(:update) do |_survey, _version, _id, attributes|
        expect(attributes).not_to have_key(:random_position)
      end
    end

    it "offers both checkboxes on a single-choice question, ticked as saved" do
      page = page_for(edit_adm_projekts_phase_mitmachbox_question_path(projekt_phase, 1))

      expect(page).to have_checked_field(label_for("questions.random_position_checkbox_label"))
      expect(page).to have_checked_field(label_for("questions.random_options_checkbox_label"))
    end

    it "offers both checkboxes on a new question" do
      page = page_for(new_adm_projekts_phase_mitmachbox_question_path(projekt_phase))

      expect(page).to have_unchecked_field(label_for("questions.random_position_checkbox_label"))
      expect(page).to have_unchecked_field(label_for("questions.random_options_checkbox_label"))
    end

    it "hides random answers on a rating question" do
      page = page_for(edit_adm_projekts_phase_mitmachbox_question_path(projekt_phase, 2))

      expect(page).to have_field(label_for("questions.random_position_checkbox_label"))
      expect(page).not_to have_field(label_for("questions.random_options_checkbox_label"))
    end

    it "hides the random position on a demographic question" do
      page = page_for(edit_adm_projekts_phase_mitmachbox_question_path(projekt_phase, 3))

      expect(page).not_to have_field(label_for("questions.random_position_checkbox_label"))
      expect(page).to have_field(label_for("questions.random_options_checkbox_label"))
    end
  end

  describe "free-text option" do
    it "sends open_answer when creating an option" do
      post options_path(1), params: option_params(open_answer: "1")

      expect(options_resource).to have_received(:create)
        .with(7, 30, 1, hash_including(label: "Sonstiges", open_answer: true))
    end

    it "sends open_answer when updating an option" do
      patch option_path(1, 11), params: option_params(open_answer: "0")

      expect(options_resource).to have_received(:update)
        .with(7, 30, 1, 11, hash_including(open_answer: false))
    end

    it "never sends open_answer for a rating question" do
      post options_path(2), params: option_params(open_answer: "1", value: "3")

      expect(options_resource).to have_received(:create) do |_survey, _version, _question, attributes|
        expect(attributes).not_to have_key(:open_answer)
      end
    end

    it "offers the free-text checkbox with its hint on a single-choice question" do
      page = page_for(edit_adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, 1, 12))

      expect(page).to have_checked_field(label_for("options.open_answer_checkbox_label"))
      expect(page).to have_text(label_for("options.open_answer_hint"))
    end

    it "offers the free-text checkbox on a multiple-choice question" do
      page = page_for(new_adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, 4))

      expect(page).to have_unchecked_field(label_for("options.open_answer_checkbox_label"))
    end

    it "has no free-text checkbox on a rating question" do
      page = page_for(new_adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, 2))

      expect(page).not_to have_field(label_for("options.open_answer_checkbox_label"))
      expect(page).not_to have_text(label_for("options.open_answer_hint"))
    end
  end

  describe "platform conflicts" do
    def alert_after
      yield
      expect(response).to redirect_to(questions_tab)
      flash[:alert]
    end

    {
      "random_position_logic" => 409,
      "random_position_partial_skip" => 422
    }.each do |api_code, status|
      it "explains #{api_code} when saving a question" do
        error_class = status == 409 ? Mitmachbox::ConflictError : Mitmachbox::ValidationError
        allow(questions_resource).to receive(:update)
          .and_raise(error_class.new(http_status: status, api_code: api_code))

        alert = alert_after { patch question_path(1), params: question_params(random_position: "1") }

        expect(alert).to eq label_for("errors.random_position_conflict")
      end

      it "explains #{api_code} when saving an option" do
        error_class = status == 409 ? Mitmachbox::ConflictError : Mitmachbox::ValidationError
        allow(options_resource).to receive(:update)
          .and_raise(error_class.new(http_status: status, api_code: api_code))

        alert = alert_after { patch option_path(1, 11), params: option_params(follow_up: "2") }

        expect(alert).to eq label_for("errors.random_position_conflict")
      end
    end

    it "explains a second free-text option whatever words the platform uses" do
      allow(options_resource).to receive(:create).and_raise(
        Mitmachbox::ValidationError.new(
          http_status: 422, api_code: "unprocessable_entity",
          api_message: "Freitext ist bei einer anderen Option dieser Frage schon gesetzt",
          details: { "open_answer" => ["ist bei einer anderen Option dieser Frage schon gesetzt"] }
        )
      )

      alert = alert_after { post options_path(1), params: option_params(open_answer: "1") }

      expect(alert).to eq label_for("errors.single_open_answer")
    end

    it "explains a second free-text option" do
      allow(options_resource).to receive(:create).and_raise(
        Mitmachbox::ValidationError.new(
          http_status: 422, api_code: "unprocessable_entity",
          api_message: "Open answer is already set on another option of this question",
          details: { "open_answer" => ["is already set on another option of this question"] }
        )
      )

      alert = alert_after { post options_path(1), params: option_params(open_answer: "1") }

      expect(alert).to eq label_for("errors.single_open_answer")
    end

    it "keeps the generic text for other platform validation errors" do
      allow(options_resource).to receive(:create).and_raise(
        Mitmachbox::ValidationError.new(
          http_status: 422, api_code: "unprocessable_entity", api_message: "Label can't be blank",
          details: { "label" => ["can't be blank"] }
        )
      )

      alert = alert_after { post options_path(1), params: option_params }

      expect(alert).to include("Label can't be blank")
    end
  end

  describe "German copy" do
    {
      "questions.random_position_checkbox_label" => "Fragen-Position zufällig",
      "questions.random_options_checkbox_label" => "Antworten in zufälliger Reihenfolge",
      "questions.open_answer_badge" => "Freitext",
      "options.open_answer_checkbox_label" => "Eigene Antwort (Freitext)",
      "options.open_answer_hint" => "Personen können hier eigenen Text eingeben (max. 500 Zeichen).",
      "errors.random_position_conflict" =>
        "Die zufällige Reihenfolge verträgt sich nicht mit den Verzweigungen dieser Frage.",
      "errors.single_open_answer" => "Pro Frage ist nur eine Freitext-Antwort möglich."
    }.each do |key, text|
      it "words #{key} as specified, with an English counterpart" do
        expect(I18n.t("adm.projekts.mitmachbox.#{key}", locale: :de)).to eq text
        expect(I18n.t("adm.projekts.mitmachbox.#{key}", locale: :en, raise: true)).to be_present
      end
    end
  end

  describe "the questions table" do
    let(:survey_page) do
      get questions_tab
      Capybara.string(response.body)
    end

    def row_for(page, prompt)
      page.find("tr", text: prompt)
    end

    def table_text(key)
      I18n.t("adm.projekts.phases.mitmachbox_survey.table.#{key}")
    end

    it "names a random position and random answers in the meta line, as text not badges" do
      meta = row_for(survey_page, "Nutzen Sie die Bibliothek?").find("[data-mitmachbox-question-meta]")

      expect(meta).to have_text table_text("random_position")
      expect(meta).to have_text table_text("random_options")
      expect(row_for(survey_page, "Nutzen Sie die Bibliothek?")).not_to have_css(".kern-badge")
    end

    it "marks the free-text option next to its answer" do
      options = row_for(survey_page, "Nutzen Sie die Bibliothek?").find("[data-mitmachbox-question-options]")

      expect(options.find("li", text: "Sonstiges")).to have_text label_for("questions.open_answer_badge")
      expect(options.find("li", text: "Ja")).not_to have_text label_for("questions.open_answer_badge")
    end

    it "shows neither on a question without those settings" do
      row = row_for(survey_page, "Kommen Sie wieder?")

      expect(row).not_to have_text table_text("random_position")
      expect(row).not_to have_text label_for("questions.open_answer_badge")
    end
  end
end

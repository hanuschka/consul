require "rails_helper"

# A question that also sits in another round of the series is a comparison
# question: its wording, type and answers stay as they are (the platform
# delivers comparison_locked and refuses changes with 409 comparison_locked;
# publishing a changed one is refused with 422 comparison_changed).
describe "Adm Mitmachbox comparison locks", type: :request do
  let(:admin) { create(:administrator).user }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:questions) do
    [
      { "id" => 1, "lineage_key" => "L1", "position" => 1, "prompt" => "Wie zufrieden sind Sie?",
        "question_type" => "single_choice", "required" => true, "comparison_locked" => true,
        "options" => [{ "id" => 11, "lineage_key" => "O11", "position" => 1, "label" => "Gut", "value" => 1 },
                      { "id" => 12, "lineage_key" => "O12", "position" => 2, "label" => "Schlecht", "value" => 2 }] },
      { "id" => 2, "lineage_key" => "L2", "position" => 2, "prompt" => "Was fehlt Ihnen <b>hier</b>?",
        "question_type" => "single_choice", "required" => false, "comparison_locked" => true,
        "options" => [{ "id" => 21, "lineage_key" => "O21", "position" => 1, "label" => "Nichts" }] },
      { "id" => 3, "lineage_key" => "L3", "position" => 3, "prompt" => "Kommen Sie wieder?",
        "question_type" => "single_choice", "required" => false, "comparison_locked" => false,
        "options" => [{ "id" => 31, "lineage_key" => "O31", "position" => 1, "label" => "Ja" }] },
      { "id" => 4, "lineage_key" => "L4", "position" => 4, "prompt" => "Wie alt sind Sie?",
        "question_type" => "single_choice", "required" => false,
        "options" => [{ "id" => 41, "lineage_key" => "O41", "position" => 1, "label" => "Unter 30" }] }
    ]
  end
  let(:survey) do
    { "id" => 7, "title" => "Umfrage", "state" => "draft", "responses_count" => 0,
      "draft_version" => { "id" => 30, "version_number" => 2 }, "current_version" => nil,
      "current_version_id" => nil }
  end

  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys, find: survey) }
  let(:versions) do
    instance_double(Mitmachbox::Resources::Versions, find: { "id" => 30, "questions" => questions })
  end
  let(:questions_resource) { instance_double(Mitmachbox::Resources::Questions, create: {}, update: {}, delete: {}) }
  let(:options_resource) { instance_double(Mitmachbox::Resources::Options, create: {}, update: {}, delete: {}) }
  let(:client) do
    instance_double(Mitmachbox::Client, surveys: surveys, versions: versions,
                                        questions: questions_resource, options: options_resource)
  end
  let(:questions_tab) { mitmachbox_questions_adm_projekts_phase_path(projekt_phase) }
  let(:note) { I18n.t("adm.projekts.phases.mitmachbox_questions.comparison_locked.note") }
  let(:badge) { I18n.t("adm.projekts.phases.mitmachbox_questions.comparison_locked.badge") }
  let(:delete_note) { I18n.t("adm.projekts.phases.mitmachbox_questions.comparison_locked.delete_note") }
  let(:list_note) { I18n.t("adm.projekts.phases.mitmachbox_questions.comparison_locked.list_note") }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def page_for(path)
    get path
    Capybara.string(response.body)
  end

  def question_path(id)
    adm_projekts_phase_mitmachbox_question_path(projekt_phase, id)
  end

  def edit_question_path(id)
    edit_adm_projekts_phase_mitmachbox_question_path(projekt_phase, id)
  end

  def option_path(question_id, option_id)
    adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, question_id, option_id)
  end

  def row_for(page, prompt)
    page.find("tr", text: prompt)
  end

  def label_for(key)
    I18n.t("adm.projekts.mitmachbox.#{key}")
  end

  describe "the questions table" do
    it "marks a comparison question with the badge and the note as its tooltip" do
      row = row_for(page_for(questions_tab), "Wie zufrieden sind Sie?")

      expect(row).to have_css(".kern-badge", text: badge)
      expect(row).to have_css(".kern-badge[title='#{note}']")
    end

    it "marks no other question" do
      page = page_for(questions_tab)

      expect(row_for(page, "Kommen Sie wieder?")).not_to have_css(".kern-badge", text: badge)
      expect(row_for(page, "Wie alt sind Sie?")).not_to have_css(".kern-badge", text: badge)
      expect(page).to have_css(".kern-badge", text: badge, count: 2)
    end

    it "explains the comparison questions once above the table, readable without hovering" do
      page = page_for(questions_tab)

      expect(page).to have_css("[data-mitmachbox-comparison-note]", text: list_note, count: 1)
      expect(I18n.t("adm.projekts.phases.mitmachbox_questions.comparison_locked.list_note", locale: :de))
        .to start_with "Vergleichsfragen: Text und Antworten bleiben gleich"
    end

    context "without comparison questions" do
      let(:questions) { super().map { |question| question.merge("comparison_locked" => false) } }

      it "has no such sentence" do
        expect(page_for(questions_tab)).not_to have_css("[data-mitmachbox-comparison-note]")
      end
    end

    it "escapes the prompt of a comparison question" do
      page = page_for(questions_tab)

      expect(page).to have_text("Was fehlt Ihnen <b>hier</b>?")
      expect(page).not_to have_css("th b")
    end

    it "keeps delete for a comparison question, with the delete note in its confirmation" do
      row = row_for(page_for(questions_tab), "Wie zufrieden sind Sie?")
      confirm = row.find("[data-turbo-method='delete']")["data-turbo-confirm"]

      expect(confirm).to include(I18n.t("adm.projekts.phases.mitmachbox_survey.delete_confirm"))
      expect(confirm).to end_with(delete_note)
    end

    it "keeps the plain delete confirmation for another question" do
      row = row_for(page_for(questions_tab), "Kommen Sie wieder?")
      confirm = row.find("[data-turbo-method='delete']")["data-turbo-confirm"]

      expect(confirm).to eq(I18n.t("adm.projekts.phases.mitmachbox_survey.delete_confirm"))
    end
  end

  describe "the edit form of a comparison question" do
    let(:page) { page_for(edit_question_path(1)) }

    it "shows the note" do
      expect(page).to have_css(".kern-alert", text: note)
    end

    it "disables the prompt and the type" do
      expect(page).to have_field("question[prompt]", disabled: true)
      expect(page).to have_select("question[question_type]", disabled: true)
    end

    it "keeps the other fields editable" do
      expect(page).to have_field(label_for("questions.required_checkbox_label"), disabled: false)
      expect(page).to have_field(label_for("questions.random_position_checkbox_label"), disabled: false)
    end

    it "lists the options without add and delete controls, but with edit" do
      expect(page).not_to have_link(label_for("questions.add_option_button"))
      expect(page).not_to have_css(".kern-table [data-turbo-method='delete']")
      expect(page).to have_css("a[href='#{edit_adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, 1, 11)}']")
    end

    it "does not show the note on another question and leaves its fields enabled" do
      other = page_for(edit_question_path(3))

      expect(other).not_to have_css(".kern-alert", text: note)
      expect(other).to have_field("question[prompt]", disabled: false)
      expect(other).to have_select("question[question_type]", disabled: false)
      expect(other).to have_link(label_for("questions.add_option_button"))
      expect(other).to have_css(".kern-table [data-turbo-method='delete']")
    end

    it "treats a question without the flag like an unlocked one" do
      other = page_for(edit_question_path(4))

      expect(other).to have_field("question[prompt]", disabled: false)
      expect(other).to have_link(label_for("questions.add_option_button"))
    end
  end

  describe "the option form of a comparison question" do
    it "shows the note and disables the label" do
      page = page_for(edit_adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, 1, 11))

      expect(page).to have_css(".kern-alert", text: note)
      expect(page).to have_field("option[label]", disabled: true)
    end

    it "disables the point of a rating" do
      questions[0]["question_type"] = "rating"
      page = page_for(edit_adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, 1, 11))

      expect(page).to have_field("option[value]", disabled: true)
    end

    it "has no save button on a locked rating, where nothing is left to submit" do
      questions[0]["question_type"] = "rating"
      page = page_for(edit_adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, 1, 11))

      expect(page).to have_css(".kern-alert", text: note)
      expect(page).not_to have_css("form button[type=submit]")
    end

    it "keeps the save button on a locked single-choice option, which has a free-text choice" do
      page = page_for(edit_adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, 1, 11))

      expect(page).to have_css("form button[type=submit]")
    end

    it "leaves the label of another question's option enabled" do
      page = page_for(edit_adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, 3, 31))

      expect(page).not_to have_css(".kern-alert", text: note)
      expect(page).to have_field("option[label]", disabled: false)
    end

    it "does not offer a new option and explains why" do
      get new_adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, 1)

      expect(response).to redirect_to(edit_question_path(1))
      expect(flash[:alert]).to eq note
    end
  end

  describe "saving" do
    it "sends neither prompt nor type of a comparison question when they are not submitted" do
      patch question_path(1), params: { question: { required: "0" } }

      expect(questions_resource).to have_received(:update) do |_survey, _version, _id, attributes|
        expect(attributes).not_to have_key(:prompt)
        expect(attributes).not_to have_key(:question_type)
        expect(attributes).to include(required: false)
      end
    end

    it "keeps the random answers flag tied to the type of the question when the type is not submitted" do
      questions[0]["question_type"] = "rating"
      patch question_path(1), params: { question: { required: "0", random_options: "1" } }

      expect(questions_resource).to have_received(:update)
        .with(7, 30, 1, hash_including(random_options: false))
    end

    it "sends prompt and type of an unlocked question as before" do
      patch question_path(3), params: { question: { prompt: "Kommen Sie wieder?", question_type: "single_choice" } }

      expect(questions_resource).to have_received(:update)
        .with(7, 30, 3, hash_including(prompt: "Kommen Sie wieder?", question_type: "single_choice"))
    end

    it "sends no label or point of a comparison option when they are not submitted" do
      patch option_path(1, 11), params: { option: { follow_up: "" } }

      expect(options_resource).to have_received(:update) do |_survey, _version, _question, _id, attributes|
        expect(attributes).not_to have_key(:label)
        expect(attributes).not_to have_key(:value)
        expect(attributes).to include(next_question_id: nil, ends_survey: false)
      end
    end

    it "answers a save of a locked rating option without any option param with no error and no update" do
      questions[0]["question_type"] = "rating"

      patch option_path(1, 11)

      expect(response).to redirect_to(edit_question_path(1))
      expect(flash[:alert]).to be_blank
      expect(options_resource).not_to have_received(:update)
    end

    it "still requires the option param on an unlocked question" do
      expect { patch option_path(3, 31) }.to raise_error(ActionController::ParameterMissing)
      expect(options_resource).not_to have_received(:update)
    end

    it "sends label and point of an unlocked option as before" do
      patch option_path(3, 31), params: { option: { label: "Vielleicht" } }

      expect(options_resource).to have_received(:update)
        .with(7, 30, 3, 31, hash_including(label: "Vielleicht", value: nil))
    end

    it "deletes a comparison question" do
      delete question_path(1)

      expect(questions_resource).to have_received(:delete).with(7, 30, 1)
      expect(response).to redirect_to(questions_tab)
    end
  end

  describe "platform refusals" do
    def refuse(resource, method, error)
      allow(resource).to receive(method).and_raise(error)
    end

    let(:locked_error) do
      Mitmachbox::ConflictError.new(http_status: 409, api_code: "comparison_locked", api_message: "platform text")
    end

    it "flashes the note for a refused question update" do
      refuse(questions_resource, :update, locked_error)

      patch question_path(1), params: { question: { prompt: "Neu", question_type: "single_choice" } }

      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq note
    end

    it "flashes the note for a refused option update" do
      refuse(options_resource, :update, locked_error)

      patch option_path(1, 11), params: { option: { label: "Neu" } }

      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq note
    end

    it "flashes the note for a refused option delete" do
      refuse(options_resource, :delete, locked_error)

      delete option_path(1, 11)

      expect(flash[:alert]).to eq note
    end

    it "flashes the note for a refused new option" do
      refuse(options_resource, :create, locked_error)

      post adm_projekts_phase_mitmachbox_question_mitmachbox_options_path(projekt_phase, 1),
           params: { option: { label: "Neu" } }

      expect(flash[:alert]).to eq note
    end
  end

  describe "publishing a changed comparison question" do
    let(:publish_path) { mitmachbox_publish_draft_adm_projekts_phase_path(projekt_phase) }

    def refuse_publish(question_ids)
      allow(versions).to receive(:publish).with(7, 30).and_raise(
        Mitmachbox::ValidationError.new(http_status: 422, api_code: "comparison_changed",
                                        api_message: "platform text",
                                        details: { "question_ids" => question_ids })
      )
    end

    def changed_text(prompts)
      I18n.t("adm.projekts.phases.mitmachbox_questions.comparison_locked.changed", questions: prompts)
    end

    it "names the questions by their prompts" do
      refuse_publish([1, 2])

      post publish_path

      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq changed_text("„Wie zufrieden sind Sie?“, „Was fehlt Ihnen <b>hier</b>?“")
    end

    it "renders the prompts escaped" do
      refuse_publish([2])

      post publish_path
      follow_redirect!

      expect(response.body).to include(ERB::Util.html_escape("„Was fehlt Ihnen <b>hier</b>?“"))
      expect(response.body).not_to include("Was fehlt Ihnen <b>hier</b>?")
    end

    it "skips ids without a matching question" do
      refuse_publish([99, 1])

      post publish_path

      expect(flash[:alert]).to eq changed_text("„Wie zufrieden sind Sie?“")
    end

    let(:unnamed_text) { I18n.t("adm.projekts.phases.mitmachbox_questions.comparison_locked.changed_unnamed") }

    it "uses the German text without a list when no id matches" do
      refuse_publish([99])

      post publish_path

      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq unnamed_text
      expect(flash[:alert]).not_to include("platform text")
    end

    it "uses the German text without a list when the platform names no question" do
      refuse_publish([])

      post publish_path

      expect(flash[:alert]).to eq unnamed_text
      expect(flash[:alert]).to eq I18n.t("adm.projekts.phases.mitmachbox_questions.comparison_locked.changed_unnamed")
    end

    it "uses the German text without a list when the draft cannot be read" do
      refuse_publish([1])
      allow(versions).to receive(:find).and_raise(Mitmachbox::ConnectionError.new)

      post publish_path

      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq unnamed_text
    end

    it "cuts a very long prompt short for the flash" do
      questions[0]["prompt"] = "x" * 300
      refuse_publish([1])

      post publish_path

      expect(flash[:alert].length).to be < 400
    end
  end

  describe "German copy" do
    it "words the lock texts as specified, with an English counterpart" do
      scope = "adm.projekts.phases.mitmachbox_questions.comparison_locked"

      expect(I18n.t("#{scope}.badge", locale: :de)).to eq "Vergleichsfrage"
      expect(I18n.t("#{scope}.changed_unnamed", locale: :de)).to eq "Einige Fragen lassen sich nicht mehr mit früheren Runden vergleichen, weil Text oder Antworten geändert wurden. Bitte prüfen Sie die Vergleichsfragen."
      expect(I18n.t("#{scope}.delete_note", locale: :de))
        .to eq "Die Frage fällt dann dauerhaft aus dem Vergleich der Runden."
      %w[badge note delete_note changed changed_unnamed].each do |key|
        expect(I18n.t("#{scope}.#{key}", locale: :en, raise: true, questions: "x")).to be_present
      end
    end
  end
end

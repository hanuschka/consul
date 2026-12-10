require "rails_helper"

# Editing the published version forks a draft silently (as the platform's own
# SPA does) and finds the edited questions and options again in the draft by
# their lineage_key.
describe "Adm Mitmachbox silent draft fork", type: :request do
  let(:admin) { create(:administrator).user }
  let(:projekt_phase) { create(:mitmachbox_phase) }

  let(:current_questions) do
    [
      { "id" => 1, "lineage_key" => "L1", "position" => 1, "prompt" => "Nutzen Sie die Bibliothek?",
        "question_type" => "single_choice", "required" => false,
        "options" => [{ "id" => 11, "lineage_key" => "O11", "label" => "Ja", "position" => 1 }] },
      { "id" => 3, "lineage_key" => "L3", "position" => 2, "prompt" => "Warum?",
        "question_type" => "single_choice", "required" => false, "options" => [] }
    ]
  end
  let(:draft_questions) do
    [
      { "id" => 2, "lineage_key" => "L1", "position" => 1, "prompt" => "Nutzen Sie die Bibliothek?",
        "question_type" => "single_choice", "required" => false,
        "options" => [{ "id" => 12, "lineage_key" => "O11", "label" => "Ja", "position" => 1 }] },
      { "id" => 4, "lineage_key" => "L3", "position" => 2, "prompt" => "Warum?",
        "question_type" => "single_choice", "required" => false, "options" => [] }
    ]
  end
  let(:draft_detail) { { "id" => 30, "version_number" => 4, "questions" => draft_questions } }

  let(:published_survey) do
    { "id" => 7, "title" => "Umfrage", "state" => "open", "responses_count" => 3,
      "draft_version" => nil, "current_version" => { "id" => 29, "version_number" => 3 },
      "current_version_id" => 29 }
  end
  let(:survey_with_draft) { published_survey.merge("draft_version" => { "id" => 30, "version_number" => 4 }) }

  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys) }
  let(:versions) { instance_double(Mitmachbox::Resources::Versions) }
  let(:questions_resource) do
    instance_double(Mitmachbox::Resources::Questions, create: {}, update: {}, delete: {}, reorder: {})
  end
  let(:options_resource) { instance_double(Mitmachbox::Resources::Options, create: {}, update: {}, delete: {}) }
  let(:client) do
    instance_double(Mitmachbox::Client, surveys: surveys, versions: versions,
                                        questions: questions_resource, options: options_resource)
  end

  let(:questions_tab) { mitmachbox_questions_adm_projekts_phase_path(projekt_phase) }
  let(:not_found) { I18n.t("adm.projekts.mitmachbox.errors.not_found") }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    allow(surveys).to receive(:find).and_return(published_survey)
    allow(versions).to receive(:find).with(7, 29).and_return("id" => 29, "questions" => current_questions)
    allow(versions).to receive(:find).with(7, 30) { draft_detail }
    allow(versions).to receive(:create).with(7) { draft_detail }
    login_as(admin)
  end

  def question_params(**extra)
    { question: { prompt: "Neue Fassung", question_type: "single_choice", required: "0" }.merge(extra) }
  end

  def option_params(**extra)
    { option: { label: "Vielleicht", value: "" }.merge(extra) }
  end

  describe "questions" do
    it "forks a draft and updates the question with the same lineage there" do
      patch adm_projekts_phase_mitmachbox_question_path(projekt_phase, 1), params: question_params

      expect(versions).to have_received(:create).with(7)
      expect(questions_resource).to have_received(:update)
        .with(7, 30, 2, hash_including(prompt: "Neue Fassung"))
      expect(response).to redirect_to(questions_tab)
    end

    it "reuses the draft a colleague opened since the page was loaded" do
      allow(surveys).to receive(:find).and_return(published_survey, survey_with_draft)

      patch adm_projekts_phase_mitmachbox_question_path(projekt_phase, 1), params: question_params

      expect(versions).not_to have_received(:create)
      expect(questions_resource).to have_received(:update).with(7, 30, 2, anything)
    end

    it "finds a published question in a draft that already existed when the page was loaded" do
      allow(surveys).to receive(:find).and_return(survey_with_draft)

      patch adm_projekts_phase_mitmachbox_question_path(projekt_phase, 1), params: question_params

      expect(versions).not_to have_received(:create)
      expect(questions_resource).to have_received(:update).with(7, 30, 2, anything)
    end

    it "uses the draft when another fork wins the race to create it" do
      allow(surveys).to receive(:find).and_return(published_survey, published_survey, survey_with_draft)
      allow(versions).to receive(:create).with(7)
        .and_raise(Mitmachbox::ConflictError.new(http_status: 409, api_code: nil))

      patch adm_projekts_phase_mitmachbox_question_path(projekt_phase, 1), params: question_params

      expect(questions_resource).to have_received(:update).with(7, 30, 2, anything)
    end

    it "sends the user back to the tab when the question is gone from the draft" do
      draft_questions.first["lineage_key"] = "L9"

      patch adm_projekts_phase_mitmachbox_question_path(projekt_phase, 1), params: question_params

      expect(questions_resource).not_to have_received(:update)
      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq not_found
    end

    it "carries the display condition over to the draft's question and options" do
      patch adm_projekts_phase_mitmachbox_question_path(projekt_phase, 3),
            params: question_params(condition_question_id: "1", condition_option_ids: ["11"])

      expect(questions_resource).to have_received(:update)
        .with(7, 30, 4, hash_including(condition_option_ids: [12]))
    end

    it "adds a new question to the forked draft" do
      post adm_projekts_phase_mitmachbox_questions_path(projekt_phase), params: question_params

      expect(versions).to have_received(:create).with(7)
      expect(questions_resource).to have_received(:create).with(7, 30, hash_including(prompt: "Neue Fassung"))
    end

    it "deletes the question with the same lineage from the forked draft" do
      delete adm_projekts_phase_mitmachbox_question_path(projekt_phase, 1)

      expect(questions_resource).to have_received(:delete).with(7, 30, 2)
    end

    it "moves the question with the same lineage in the forked draft" do
      patch move_down_adm_projekts_phase_mitmachbox_question_path(projekt_phase, 1)

      expect(questions_resource).to have_received(:reorder).with(7, 30, question_ids: [4, 2])
    end

    it "translates a dragged order of published questions into the draft's ids" do
      patch reorder_adm_projekts_phase_mitmachbox_questions_path(projekt_phase),
            params: { tree: [{ id: "3", children: [] }, { id: "1", children: [] }] }, as: :json

      expect(versions).to have_received(:create).with(7)
      expect(questions_resource).to have_received(:reorder).with(7, 30, question_ids: [4, 2])
      expect(response).to have_http_status(:ok)
    end

    it "opens the edit form of a published question without forking" do
      get edit_adm_projekts_phase_mitmachbox_question_path(projekt_phase, 1)

      expect(response).to have_http_status(:ok)
      expect(versions).not_to have_received(:create)
    end

    it "opens the new question form without forking" do
      get new_adm_projekts_phase_mitmachbox_question_path(projekt_phase)

      expect(response).to have_http_status(:ok)
      expect(versions).not_to have_received(:create)
    end
  end

  describe "options" do
    it "adds the option to the question with the same lineage in the forked draft" do
      post adm_projekts_phase_mitmachbox_question_mitmachbox_options_path(projekt_phase, 1), params: option_params

      expect(versions).to have_received(:create).with(7)
      expect(options_resource).to have_received(:create).with(7, 30, 2, hash_including(label: "Vielleicht"))
      expect(response).to redirect_to(edit_adm_projekts_phase_mitmachbox_question_path(projekt_phase, 2))
    end

    it "updates the option with the same lineage in the forked draft" do
      patch adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, 1, 11),
            params: option_params

      expect(options_resource).to have_received(:update).with(7, 30, 2, 12, hash_including(label: "Vielleicht"))
    end

    it "deletes the option with the same lineage from the forked draft" do
      delete adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, 1, 11)

      expect(options_resource).to have_received(:delete).with(7, 30, 2, 12)
    end

    it "carries the follow-up question over to the draft" do
      patch adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, 1, 11),
            params: option_params(follow_up: "3")

      expect(options_resource).to have_received(:update)
        .with(7, 30, 2, 12, hash_including(next_question_id: 4, ends_survey: false))
    end

    it "sends the user back to the tab when the option is gone from the draft" do
      draft_questions.first["options"].first["lineage_key"] = "O99"

      patch adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, 1, 11),
            params: option_params

      expect(options_resource).not_to have_received(:update)
      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq not_found
    end

    it "opens the edit form of a published option without forking" do
      get edit_adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, 1, 11)

      expect(response).to have_http_status(:ok)
      expect(versions).not_to have_received(:create)
    end
  end
end

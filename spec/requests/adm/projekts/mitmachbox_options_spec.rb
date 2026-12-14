require "rails_helper"

describe "Adm Mitmachbox options", type: :request do
  let(:phase) { create(:mitmachbox_phase) }
  let(:projekt) { phase.projekt }
  let(:actor) { create(:administrator).user }
  let(:configured) { true }
  let(:draft_version) { { "id" => 30, "version_number" => 2 } }
  let(:survey) { { "id" => 7, "title" => "Umfrage", "state" => "draft", "draft_version" => draft_version } }
  let(:existing_option) do
    { "id" => 501, "label" => "Yes", "value" => nil, "next_question_id" => nil, "ends_survey" => false }
  end
  let(:full_options) do
    (601..605).map do |id|
      { "id" => id, "label" => "Option #{id}", "value" => nil,
        "next_question_id" => nil, "ends_survey" => false }
    end
  end
  let(:questions) do
    [
      { "id" => 101, "prompt" => "Pick one", "question_type" => "single_choice", "position" => 1,
        "options" => [existing_option] },
      { "id" => 102, "prompt" => "Rate it", "question_type" => "rating", "position" => 2,
        "options" => [{ "id" => 502, "label" => "Good", "value" => 3 }] },
      { "id" => 103, "prompt" => "Pick many", "question_type" => "multiple_choice", "position" => 3,
        "options" => [{ "id" => 503, "label" => "Red" }] },
      { "id" => 104, "prompt" => "Pick another", "question_type" => "single_choice", "position" => 4,
        "options" => full_options }
    ]
  end

  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys, find: survey) }
  let(:versions) do
    instance_double(Mitmachbox::Resources::Versions, find: { "id" => 30, "questions" => questions })
  end
  let(:options) { instance_double(Mitmachbox::Resources::Options, create: {}, update: {}, delete: {}) }
  let(:client) { instance_double(Mitmachbox::Client, surveys: surveys, versions: versions, options: options) }
  let(:questions_tab) { mitmachbox_questions_adm_projekts_phase_path(phase) }

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(configured)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(actor)
  end

  def question_path(id)
    edit_adm_projekts_phase_mitmachbox_question_path(phase, id)
  end

  def create_option(question_id, **attributes)
    post adm_projekts_phase_mitmachbox_question_mitmachbox_options_path(phase, question_id),
         params: { option: attributes }
  end

  def update_option(question_id, option_id, **attributes)
    patch adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(phase, question_id, option_id),
          params: { option: attributes }
  end

  def delete_option(question_id, option_id)
    delete adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(phase, question_id, option_id)
  end

  def manager_user(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  def alert_for(key, **options)
    I18n.t("adm.projekts.mitmachbox.errors.#{key}", **options)
  end

  describe "creating an option" do
    it "adds it to the draft and returns to the question" do
      create_option(101, label: "No", follow_up: "")

      expect(options).to have_received(:create)
        .with(7, 30, 101, label: "No", value: nil, next_question_id: nil, ends_survey: false,
                          open_answer: false)
      expect(response).to redirect_to question_path(101)
      expect(flash[:notice]).to eq I18n.t("adm.projekts.mitmachbox.options.created")
    end

    it "sends the follow-up question of a single choice question" do
      create_option(101, label: "No", follow_up: "103")

      expect(options).to have_received(:create)
        .with(7, 30, 101, label: "No", value: nil, next_question_id: 103, ends_survey: false,
                          open_answer: false)
    end

    it "ends the survey after the option when the follow-up is end" do
      create_option(101, label: "No", follow_up: "end")

      expect(options).to have_received(:create)
        .with(7, 30, 101, label: "No", value: nil, next_question_id: nil, ends_survey: true,
                          open_answer: false)
    end

    it "sends no follow-up for a question that is not single choice" do
      create_option(103, label: "Blue", follow_up: "end")

      expect(options).to have_received(:create)
        .with(7, 30, 103, label: "Blue", value: nil, open_answer: false)
    end

    it "sends the score of a rating question as a number" do
      create_option(102, label: "Excellent", value: "4")

      expect(options).to have_received(:create).with(7, 30, 102, label: "Excellent", value: 4)
    end

    it "refuses a sixth option" do
      create_option(104, label: "One too many")

      expect(options).not_to have_received(:create)
      expect(response).to redirect_to question_path(104)
      expect(flash[:alert]).to eq alert_for(:max_options_reached)
    end

    it "explains an option the platform does not accept on the questions tab" do
      allow(options).to receive(:create)
        .and_raise(Mitmachbox::ValidationError.new(api_message: "Label is too long"))

      create_option(101, label: "No", follow_up: "")

      expect(response).to redirect_to questions_tab
      expect(flash[:alert]).to eq alert_for(:validation, message: "Label is too long")
    end
  end

  describe "changing an option" do
    it "sends the changed attributes including the follow-up for a single choice question" do
      update_option(101, 501, label: "Maybe", follow_up: "103")

      expect(options).to have_received(:update)
        .with(7, 30, 101, 501,
              { label: "Maybe", value: nil, next_question_id: 103, ends_survey: false, open_answer: false })
      expect(response).to redirect_to question_path(101)
      expect(flash[:notice]).to eq I18n.t("adm.projekts.mitmachbox.options.updated")
    end

    it "sends label and score only for a rating question" do
      update_option(102, 502, label: "Fine", value: "2")

      expect(options).to have_received(:update).with(7, 30, 102, 502, { label: "Fine", value: 2 })
    end

    it "does not touch an option that is not in the question" do
      update_option(101, 999, label: "Maybe")

      expect(options).not_to have_received(:update)
      expect(response).to redirect_to questions_tab
      expect(flash[:alert]).to eq alert_for(:not_found)
    end
  end

  describe "deleting an option" do
    it "removes it from the draft" do
      delete_option(101, 501)

      expect(options).to have_received(:delete).with(7, 30, 101, 501)
      expect(response).to redirect_to question_path(101)
      expect(flash[:notice]).to eq I18n.t("adm.projekts.mitmachbox.options.destroyed")
    end

    it "does not delete an option of another question" do
      delete_option(101, 502)

      expect(options).not_to have_received(:delete)
      expect(flash[:alert]).to eq alert_for(:not_found)
    end
  end

  describe "when the question is not in the draft" do
    it "sends the manager to the questions tab" do
      delete_option(555, 501)

      expect(options).not_to have_received(:delete)
      expect(response).to redirect_to questions_tab
      expect(flash[:alert]).to eq alert_for(:not_found)
    end
  end

  describe "without a draft" do
    let(:draft_version) { nil }

    # The editor opens a draft from the published version on the first change
    # (see mitmachbox_draft_fork_spec.rb) instead of refusing it.
    it "opens a draft first and adds the option to it" do
      allow(versions).to receive(:create)
        .and_return({ "id" => 31, "version_number" => 3, "questions" => questions })

      create_option(101, label: "No")

      expect(versions).to have_received(:create).with(7)
      expect(options).to have_received(:create).with(7, 31, 101, hash_including(label: "No"))
      expect(response).to redirect_to question_path(101)
    end
  end

  describe "without a usable survey" do
    context "when the Mitmachbox integration is not configured" do
      let(:configured) { false }

      it "sends the manager to the questions tab and does nothing" do
        create_option(101, label: "No")

        expect(response).to redirect_to questions_tab
        expect(Mitmachbox::Client).not_to have_received(:new)
      end
    end

    context "when the phase has no remote survey yet" do
      let(:phase) { create(:mitmachbox_phase, mitmachbox_survey_id: nil) }

      it "sends the manager to the questions tab and does nothing" do
        delete_option(101, 501)

        expect(response).to redirect_to questions_tab
        expect(options).not_to have_received(:delete)
      end
    end
  end

  describe "access" do
    context "as a projekt manager with manage on the projekt" do
      let(:actor) { manager_user(:manage) }

      it "may delete an option" do
        delete_option(101, 501)

        expect(options).to have_received(:delete).with(7, 30, 101, 501)
      end
    end

    context "as a projekt manager with another permission only" do
      let(:actor) { manager_user(:moderate) }

      it "is redirected" do
        delete_option(101, 501)

        expect(response).to redirect_to root_path
        expect(options).not_to have_received(:delete)
      end
    end

    context "as a plain user" do
      let(:actor) { create(:user) }

      it "is redirected" do
        delete_option(101, 501)

        expect(response).to redirect_to root_path
        expect(options).not_to have_received(:delete)
      end
    end
  end
end

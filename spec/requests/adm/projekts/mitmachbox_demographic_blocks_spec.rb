require "rails_helper"

# Inserting the platform's demographic building blocks (age, gender, living
# situation; formal or informal address) from the questions tab. The insert
# forks a draft first, like every other change.
describe "Adm Mitmachbox demographic blocks", type: :request do
  let(:admin) { create(:administrator).user }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:state) { "open" }
  let(:draft_version) { nil }
  let(:question_count) { 2 }

  let(:current_questions) do
    (1..question_count).map do |index|
      { "id" => index, "lineage_key" => "L#{index}", "position" => index, "prompt" => "Frage #{index}",
        "question_type" => "single_choice", "required" => false, "options" => [] }
    end
  end
  let(:draft_questions) do
    current_questions.map { |question| question.merge("id" => question["id"] + 100) }
  end
  let(:draft_detail) { { "id" => 30, "version_number" => 4, "questions" => draft_questions } }
  let(:survey) do
    { "id" => 7, "title" => "Umfrage", "state" => state, "responses_count" => 0,
      "draft_version" => draft_version, "current_version" => { "id" => 29, "version_number" => 3 },
      "current_version_id" => 29 }
  end

  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys, find: survey) }
  let(:versions) { instance_double(Mitmachbox::Resources::Versions) }
  let(:questions_resource) { instance_double(Mitmachbox::Resources::Questions, insert_block: {}) }
  let(:client) do
    instance_double(Mitmachbox::Client, surveys: surveys, versions: versions, questions: questions_resource)
  end
  let(:questions_tab) { mitmachbox_questions_adm_projekts_phase_path(projekt_phase) }
  let(:insert_path) { insert_block_adm_projekts_phase_mitmachbox_questions_path(projekt_phase) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    allow(versions).to receive(:find).with(7, 29).and_return("id" => 29, "questions" => current_questions)
    allow(versions).to receive(:find).with(7, 30) { draft_detail }
    allow(versions).to receive(:create).with(7) { draft_detail }
    login_as(admin)
  end

  def label_for(key)
    I18n.t("adm.projekts.mitmachbox.#{key}")
  end

  def questions_page
    get questions_tab
    Capybara.string(response.body)
  end

  describe "inserting a block" do
    it "forks a draft, inserts the block into it and returns to the questions tab" do
      post insert_path, params: { building_block: "age", address: "du" }

      expect(versions).to have_received(:create).with(7)
      expect(questions_resource).to have_received(:insert_block)
        .with(7, 30, building_block: "age", address: "du")
      expect(response).to redirect_to(questions_tab)
      expect(flash[:notice]).to eq label_for("questions.block_inserted")
    end

    it "reuses an existing draft" do
      survey["draft_version"] = { "id" => 30, "version_number" => 4 }

      post insert_path, params: { building_block: "occupation", address: "sie" }

      expect(versions).not_to have_received(:create)
      expect(questions_resource).to have_received(:insert_block)
        .with(7, 30, building_block: "occupation", address: "sie")
    end

    it "explains a block that is already in the survey" do
      allow(questions_resource).to receive(:insert_block).and_raise(
        Mitmachbox::ConflictError.new(http_status: 409, api_code: "building_block_exists")
      )

      post insert_path, params: { building_block: "gender", address: "sie" }

      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq label_for("errors.building_block_exists")
    end

    it "rejects an unknown block without calling the platform" do
      post insert_path, params: { building_block: "income", address: "du" }

      expect(questions_resource).not_to have_received(:insert_block)
      expect(versions).not_to have_received(:create)
      expect(response).to redirect_to(questions_tab)
      expect(flash[:alert]).to eq label_for("errors.invalid_block")
    end

    it "rejects an unknown address without calling the platform" do
      post insert_path, params: { building_block: "age", address: "ihr" }

      expect(questions_resource).not_to have_received(:insert_block)
      expect(flash[:alert]).to eq label_for("errors.invalid_block")
    end

    it "refuses a block when the survey is full" do
      allow(versions).to receive(:find).with(7, 29)
        .and_return("id" => 29, "questions" => (1..20).map { |index| { "id" => index, "position" => index } })

      post insert_path, params: { building_block: "age", address: "du" }

      expect(questions_resource).not_to have_received(:insert_block)
      expect(flash[:alert]).to eq label_for("errors.max_questions_reached")
    end
  end

  describe "the questions tab" do
    it "offers the block form with all blocks and both forms of address" do
      page = questions_page

      expect(page).to have_css("button", text: label_for("questions.block_button"))
      form = page.find("form[action='#{insert_path}']")
      expect(form).to have_select("building_block", options: %w[age gender occupation].map do |block|
        label_for("questions.building_blocks.#{block}")
      end)
      expect(form).to have_select("address", options: %w[sie du].map do |address|
        label_for("questions.block_addresses.#{address}")
      end)
    end

    context "when the survey is archived" do
      let(:state) { "archived" }

      it "hides the block form" do
        page = questions_page

        expect(page).not_to have_css("button", text: label_for("questions.block_button"))
        expect(page).not_to have_css("form[action='#{insert_path}']")
      end
    end

    context "when the survey has 20 questions" do
      let(:question_count) { 20 }

      it "hides the block button" do
        page = questions_page

        expect(page).not_to have_css("button", text: label_for("questions.block_button"))
        expect(page).not_to have_css("form[action='#{insert_path}']")
      end
    end
  end

  describe "German copy" do
    {
      "questions.block_button" => "Baustein einfügen",
      "questions.building_blocks.age" => "Alter",
      "questions.building_blocks.gender" => "Geschlecht",
      "questions.building_blocks.occupation" => "Lebenssituation",
      "questions.block_addresses.sie" => "Sie",
      "questions.block_addresses.du" => "du",
      "errors.building_block_exists" => "Dieser Baustein ist schon in der Umfrage."
    }.each do |key, text|
      it "words #{key} as specified, with an English counterpart" do
        expect(I18n.t("adm.projekts.mitmachbox.#{key}", locale: :de)).to eq text
        expect(I18n.t("adm.projekts.mitmachbox.#{key}", locale: :en, raise: true)).to be_present
      end
    end
  end
end

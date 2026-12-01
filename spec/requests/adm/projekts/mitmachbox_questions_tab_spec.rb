require "rails_helper"

# One question list without visible versions: the tab shows the draft when one
# exists, otherwise the published version, and edits fork a draft silently.
describe "Adm Mitmachbox questions tab", type: :request do
  let(:admin) { create(:administrator).user }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:current_questions) do
    [{ "id" => 1, "lineage_key" => "L1", "position" => 1, "prompt" => "Nutzen Sie die Bibliothek?",
       "question_type" => "single_choice", "required" => true, "options" => [] }]
  end
  let(:draft_questions) do
    [{ "id" => 2, "lineage_key" => "L1", "position" => 1, "prompt" => "Wie oft kommen Sie hierher?",
       "question_type" => "single_choice", "required" => false, "options" => [] }]
  end
  let(:current_version) { { "id" => 29, "version_number" => 3 } }
  let(:draft_version) { { "id" => 30, "version_number" => 4 } }
  let(:state) { "open" }
  let(:survey) do
    { "id" => 7, "title" => "Umfrage", "state" => state, "responses_count" => 29,
      "draft_version" => draft_version, "current_version" => current_version,
      "current_version_id" => current_version&.fetch("id") }
  end
  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys, find: survey) }
  let(:versions) { instance_double(Mitmachbox::Resources::Versions) }
  let(:client) { instance_double(Mitmachbox::Client, surveys: surveys, versions: versions) }
  let(:publish_path) { mitmachbox_publish_draft_adm_projekts_phase_path(projekt_phase) }
  let(:publish_bar_text) { I18n.t("adm.projekts.phases.mitmachbox_questions.publish_bar_text") }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    allow(versions).to receive(:find).with(7, 29).and_return("id" => 29, "questions" => current_questions)
    allow(versions).to receive(:find).with(7, 30).and_return("id" => 30, "questions" => draft_questions)
    login_as(admin)
  end

  def tab
    get mitmachbox_questions_adm_projekts_phase_path(projekt_phase)
    Capybara.string(response.body)
  end

  def t_tab(key, **options)
    I18n.t("adm.projekts.phases.mitmachbox_survey.#{key}", **options)
  end

  def test_run_path(version)
    mitmachbox_test_run_adm_projekts_phase_path(projekt_phase, version: version)
  end

  def test_run_dialog(page)
    page.find("dialog[data-controller='mitmachbox-dialog']", visible: :all)
  end

  def edit_path(question_id)
    edit_adm_projekts_phase_mitmachbox_question_path(projekt_phase, question_id)
  end

  def new_question_path
    new_adm_projekts_phase_mitmachbox_question_path(projekt_phase)
  end

  it "does not show the survey card or the end section, which live on the overview and the settings" do
    page = tab

    expect(page).not_to have_text(t_tab("survey_scope_note"))
    expect(page).not_to have_text(t_tab("archive_row_text"))
  end

  it "does not repeat the publish message in the header hint" do
    expect(tab).not_to have_css(".adm-hint__text", text: publish_bar_text)
  end

  context "with only a published version" do
    let(:draft_version) { nil }

    it "lists its questions as editable, without a publish bar" do
      page = tab

      expect(page).to have_text("Nutzen Sie die Bibliothek?")
      expect(page).to have_link(href: edit_path(1))
      expect(page).to have_link(href: new_question_path)
      expect(page).not_to have_text(publish_bar_text)
      expect(page).not_to have_css("form[action='#{publish_path}']")
    end

    it "shows no version numbers" do
      expect(tab).not_to have_text("Version 3")
    end

    it "runs the test run on the published version" do
      frame = test_run_dialog(tab).find("turbo-frame#mitmachbox_test_run", visible: :all)

      expect(frame["src"]).to eq test_run_path("current")
    end

    it "never creates a draft just by showing the tab" do
      allow(versions).to receive(:create)

      tab

      expect(versions).not_to have_received(:create)
    end
  end

  context "with a draft next to the published version" do
    it "lists only the draft's questions" do
      page = tab

      expect(page).to have_text("Wie oft kommen Sie hierher?")
      expect(page).not_to have_text("Nutzen Sie die Bibliothek?")
      expect(page).to have_link(href: edit_path(2))
    end

    it "shows the publish bar with the publish form" do
      page = tab

      expect(page).to have_text(publish_bar_text)
      expect(page).to have_css("form[action='#{publish_path}'] button", text: t_tab("publish_button"))
    end

    it "warns before publishing that the answers to changed questions are counted separately" do
      confirm = tab.find("form[action='#{publish_path}']")["data-turbo-confirm"]

      expect(confirm).to include(t_tab("publish_confirm_replace"))
      expect(confirm).to include(t_tab("publish_confirm_while_open"))
      expect(confirm).not_to match(/Version|version/)
    end

    it "runs the test run on the draft" do
      frame = test_run_dialog(tab).find("turbo-frame#mitmachbox_test_run", visible: :all)

      expect(frame["src"]).to eq test_run_path("draft")
      expect(frame["loading"]).to eq "lazy"
    end

    it "opens the test run from a button instead of a link to a separate page" do
      page = tab
      dialog = test_run_dialog(page)
      trigger = page.find("button[aria-controls='#{dialog["id"]}']", text: t_tab("test_run_button"))

      expect(trigger).to be_present
      expect(page).not_to have_link(href: test_run_path("draft"))
      expect(dialog).to have_button(t_tab("test_run_close_button"), visible: :all)
    end
  end

  context "with an empty draft" do
    let(:draft_questions) { [] }

    it "offers neither publishing nor a test run" do
      page = tab

      expect(page).to have_text(t_tab("no_questions"))
      expect(page).not_to have_css("form[action='#{publish_path}']")
      expect(page).not_to have_css("dialog[data-controller='mitmachbox-dialog']", visible: :all)
    end
  end

  context "before the first version is published" do
    let(:state) { "draft" }
    let(:current_version) { nil }

    it "warns that the questions are transferred to the boxes, without mentioning versions" do
      confirm = tab.find("form[action='#{publish_path}']")["data-turbo-confirm"]

      expect(confirm).to include(t_tab("publish_confirm_first"))
      expect(confirm).not_to include(t_tab("publish_confirm_while_open"))
      expect(confirm).not_to match(/Version|version/)
    end
  end

  context "with 20 questions" do
    let(:draft_questions) do
      (1..20).map do |number|
        { "id" => 100 + number, "lineage_key" => "L#{number}", "position" => number,
          "prompt" => "Frage #{number}", "question_type" => "single_choice", "required" => false,
          "options" => [] }
      end
    end

    it "hides adding a question and says why" do
      page = tab

      expect(page).not_to have_link(href: new_question_path)
      expect(page).to have_text(t_tab("max_questions_hint"))
      expect(t_tab("max_questions_hint")).not_to match(/Version|version/)
    end
  end

  context "when the survey is archived" do
    let(:state) { "archived" }

    it "shows the questions without any edit controls" do
      page = tab

      expect(page).to have_text("Wie oft kommen Sie hierher?")
      expect(page).not_to have_link(href: edit_path(2))
      expect(page).not_to have_link(href: new_question_path)
      expect(page).not_to have_css("[data-sortable-handle]")
      expect(page).not_to have_css("form[action='#{publish_path}']")
    end
  end

  describe "languages section" do
    let(:languages_path) { languages_adm_projekts_phase_mitmachbox_translations_path(projekt_phase) }
    let(:language_details) do
      { "languages" => ["en"], "language_names" => { "de" => "Deutsch", "en" => "Englisch" },
        "available_languages" => [{ "code" => "ls", "name" => "Leichte Sprache" },
                                  { "code" => "en", "name" => "Englisch" }],
        "translation_status" => { "en" => { "current" => 2, "stale" => 0, "missing" => 1 } } }
    end

    before do
      allow(versions).to receive(:find).with(7, 30).and_return(language_details.merge("id" => 30, "questions" => draft_questions))
    end

    it "sits below the question list with the choice and a status line per chosen language" do
      page = tab

      expect(page).to have_css("form[action='#{languages_path}']")
      expect(page).to have_checked_field("Englisch")
      expect(page).to have_unchecked_field("Leichte Sprache")
      expect(page).to have_text(I18n.t("adm.projekts.mitmachbox.languages.status",
                                       language: "Englisch", current: 2, total: 3))
    end

    it "offers no change when the survey is archived" do
      survey["state"] = "archived"
      page = tab

      expect(page).to have_css("form[action='#{languages_path}'] input[disabled]", count: 2)
      expect(page).not_to have_css("form[action='#{languages_path}'] button")
    end

  end

  it "shows no languages section when the platform sends no language list" do
    expect(tab).not_to have_css("form[action='#{languages_adm_projekts_phase_mitmachbox_translations_path(projekt_phase)}']")
  end

  context "when Mitmachbox is not configured" do
    before { allow(Mitmachbox).to receive(:configured?).and_return(false) }

    it "points back to the overview with one line and a link" do
      page = tab

      expect(page).to have_text(I18n.t("adm.projekts.phases.mitmachbox_overview.setup_first"))
      expect(page).to have_link(href: mitmachbox_overview_adm_projekts_phase_path(projekt_phase))
    end
  end
end

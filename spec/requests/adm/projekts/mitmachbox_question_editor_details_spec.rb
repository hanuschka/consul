require "rails_helper"

# Details of the question editor from the Etappe 2 acceptance: a follow-up
# that can never be shown, numbered follow-up choices, the building block
# dialog, and page titles that name the phase.
describe "Adm Mitmachbox question editor details", type: :request do
  let(:admin) { create(:administrator).user }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:questions) do
    [
      { "id" => 1, "lineage_key" => "L1", "position" => 1, "prompt" => "Was wünschen Sie sich?",
        "question_type" => "single_choice", "required" => false,
        "options" => [{ "id" => 11, "lineage_key" => "O11", "position" => 1, "label" => "Schaukel",
                        "next_question_id" => 3 },
                      { "id" => 12, "lineage_key" => "O12", "position" => 2, "label" => "Rutsche" }] },
      { "id" => 2, "lineage_key" => "L2", "position" => 2, "prompt" => "Wie alt sind Sie?",
        "question_type" => "single_choice", "required" => false, "demographic" => "age",
        "options" => [{ "id" => 21, "lineage_key" => "O21", "position" => 1, "label" => "18–29" },
                      { "id" => 22, "lineage_key" => "O22", "position" => 2, "label" => "65 und älter" }] },
      { "id" => 3, "lineage_key" => "L3", "position" => 3, "prompt" => "Welches Geschlecht haben Sie?",
        "question_type" => "single_choice", "required" => false,
        "condition" => { "question_id" => 2, "option_ids" => [21] },
        "options" => [{ "id" => 31, "lineage_key" => "O31", "position" => 1, "label" => "weiblich" }] },
      { "id" => 4, "lineage_key" => "L4", "position" => 4, "prompt" => "Noch etwas?",
        "question_type" => "single_choice", "required" => false,
        "options" => [{ "id" => 41, "lineage_key" => "O41", "position" => 1, "label" => "Nein" }] }
    ]
  end
  let(:survey) do
    { "id" => 7, "title" => "Umfrage", "state" => "draft", "responses_count" => 0,
      "draft_version" => { "id" => 30, "version_number" => 1 }, "current_version" => nil,
      "current_version_id" => nil }
  end
  let(:client) do
    instance_double(Mitmachbox::Client,
                    surveys: instance_double(Mitmachbox::Resources::Surveys, find: survey),
                    versions: instance_double(Mitmachbox::Resources::Versions,
                                              find: { "id" => 30, "questions" => questions }))
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def visit_page(path)
    get path
    Capybara.string(response.body)
  end

  def questions_tab
    visit_page(mitmachbox_questions_adm_projekts_phase_path(projekt_phase))
  end

  def edit_question(id)
    visit_page(edit_adm_projekts_phase_mitmachbox_question_path(projekt_phase, id))
  end

  def edit_option(question_id, option_id)
    visit_page(edit_adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, question_id, option_id))
  end

  def t_table(key, **options)
    I18n.t("adm.projekts.phases.mitmachbox_survey.table.#{key}", **options)
  end

  def t_options(key, **options)
    I18n.t("adm.projekts.mitmachbox.options.#{key}", **options)
  end

  def t_questions(key, **options)
    I18n.t("adm.projekts.mitmachbox.questions.#{key}", **options)
  end

  describe "a follow-up that can never be shown on that way" do
    it "is marked next to the answer in the questions list" do
      options = questions_tab.find("tbody tr", text: "Was wünschen Sie sich?").find("[data-mitmachbox-question-options]")
      badge = options.find("li", text: "Schaukel").find("[data-mitmachbox-unreachable]")

      expect(badge).to have_text t_table("branch_unreachable")
      expect(badge["title"]).to eq t_table("branch_unreachable_title", number: 3, source: 2)
      expect(options.find("li", text: "Rutsche")).not_to have_css("[data-mitmachbox-unreachable]")
    end

    it "is marked in the answers table of the question" do
      cell = edit_question(1).find("tr", text: "Schaukel").find("[data-mitmachbox-follow-up]")

      expect(cell.find("[data-mitmachbox-unreachable]")).to have_text t_table("branch_unreachable")
      expect(edit_question(1).find("tr", text: "Rutsche")).not_to have_css("[data-mitmachbox-unreachable]")
    end

    it "is marked among the follow-up choices of the answer form" do
      labels = edit_option(1, 11).all("select#option_follow_up option").map(&:text)

      expect(labels).to include t_options("follow_up_choice_unreachable",
                                          choice: t_options("follow_up_choice", number: 3,
                                                                                prompt: "Welches Geschlecht haben Sie?"))
      expect(labels).to include t_options("follow_up_choice", number: 2, prompt: "Wie alt sind Sie?")
    end

    it "is worded in German as specified" do
      expect(I18n.t("adm.projekts.phases.mitmachbox_survey.table.branch_unreachable", locale: :de))
        .to eq "auf diesem Weg nie gestellt"
      expect(I18n.t("adm.projekts.phases.mitmachbox_survey.table.branch_unreachable_title",
                    number: 3, source: 2, locale: :de))
        .to eq "Frage 3 hängt von Frage 2 ab, die nach dieser Antwort nicht kommt. Die Umfrage überspringt Frage 3 dann."
    end
  end

  describe "the follow-up choices" do
    it "name each question with its number, like the display condition" do
      labels = edit_option(1, 12).all("select#option_follow_up option").map(&:text)

      expect(labels).to eq [
        t_options("follow_up_next"),
        t_options("follow_up_choice", number: 2, prompt: "Wie alt sind Sie?"),
        t_options("follow_up_choice_unreachable",
                  choice: t_options("follow_up_choice", number: 3, prompt: "Welches Geschlecht haben Sie?")),
        t_options("follow_up_choice", number: 4, prompt: "Noch etwas?"),
        t_options("follow_up_end")
      ]
    end

    it "use the whole width of the form" do
      select = edit_option(1, 12).find("select#option_follow_up")

      expect(select.ancestor(".kern-col-md-10")).to be_present
    end
  end

  describe "the building block dialog" do
    let(:dialog) { questions_tab.find("dialog#mitmachbox-insert-block-dialog", visible: :all) }

    it "has a visible heading that names it" do
      heading = dialog.find("h2", visible: :all)

      expect(heading.text(:all)).to eq t_questions("block_dialog_title")
      expect(dialog["aria-labelledby"]).to eq heading["id"]
    end

    it "puts each field under its label as a KERN select" do
      %w[building_block address].each do |name|
        select = dialog.find(".kern-form-input__select-wrapper select.kern-form-input__select[name='#{name}']",
                             visible: :all)

        expect(dialog).to have_css("label.kern-label[for='#{select["id"]}']", visible: :all)
      end
    end

    it "says which blocks the survey already asks" do
      labels = dialog.all("select[name='building_block'] option", visible: :all).map { |option| option.text(:all) }

      expect(labels).to eq [
        t_questions("block_already_asked", block: t_questions("building_blocks.age"), number: 2),
        t_questions("building_blocks.gender"),
        t_questions("building_blocks.occupation")
      ]
      expect(I18n.t("adm.projekts.mitmachbox.questions.block_already_asked", block: "Alter", number: 2, locale: :de))
        .to eq "Alter (gibt es schon als Frage 2)"
    end
  end

  describe "page titles" do
    it "name the phase and the page of the question and answer forms" do
      new_page = visit_page(new_adm_projekts_phase_mitmachbox_question_path(projekt_phase))
      expect(new_page.title).to include "#{projekt_phase.title} | #{I18n.t("adm.projekts.mitmachbox_questions.new.title")}"

      expect(edit_question(1).title)
        .to include "#{projekt_phase.title} | #{I18n.t("adm.projekts.mitmachbox_questions.edit.title")}"
      expect(edit_option(1, 11).title)
        .to include "#{projekt_phase.title} | #{I18n.t("adm.projekts.mitmachbox_options.edit.title")}"

      new_option = visit_page(new_adm_projekts_phase_mitmachbox_question_mitmachbox_option_path(projekt_phase, 1))
      expect(new_option.title)
        .to include "#{projekt_phase.title} | #{I18n.t("adm.projekts.mitmachbox_options.new.title")}"
    end

    it "call an answer an answer" do
      expect(I18n.t("adm.projekts.mitmachbox_options.edit.title", locale: :de)).to eq "Antwort bearbeiten"
      expect(I18n.t("adm.projekts.mitmachbox_options.new.title", locale: :de)).to eq "Antwort hinzufügen"
      expect(I18n.t("adm.projekts.mitmachbox.questions.add_option_button", locale: :de)).to eq "Antwort hinzufügen"
    end
  end
end

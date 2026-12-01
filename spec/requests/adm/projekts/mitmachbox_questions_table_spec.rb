require "rails_helper"

# The questions table reads like the platform's question list: one row per
# question with its answers, where each answer leads, and an indented row for a
# question that is only asked after certain answers.
describe "Adm Mitmachbox questions table", type: :request do
  let(:admin) { create(:administrator).user }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:questions) do
    [
      { "id" => 1, "lineage_key" => "L1", "position" => 1, "prompt" => "Waren Sie schon im Park?",
        "question_type" => "single_choice", "required" => true,
        "options" => [{ "id" => 11, "lineage_key" => "O11", "position" => 1, "label" => "Ja",
                        "next_question_id" => 3 },
                      { "id" => 12, "lineage_key" => "O12", "position" => 2, "label" => "Nein",
                        "ends_survey" => true },
                      { "id" => 13, "lineage_key" => "O13", "position" => 3, "label" => "Weiß nicht" }] },
      { "id" => 2, "lineage_key" => "L2", "position" => 2, "prompt" => "Was fehlt Ihnen?",
        "question_type" => "multiple_choice", "required" => false,
        "condition" => { "question_id" => 1, "option_ids" => [11, 13] },
        "options" => [{ "id" => 21, "lineage_key" => "O21", "position" => 1, "label" => "Bänke" }] },
      { "id" => 3, "lineage_key" => "L3", "position" => 3, "prompt" => "Wie gefällt er Ihnen?",
        "question_type" => "rating", "required" => false,
        "options" => (1..5).map { |n| { "id" => 30 + n, "lineage_key" => "O3#{n}", "position" => n, "label" => n.to_s } } }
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

  let(:page) do
    get mitmachbox_questions_adm_projekts_phase_path(projekt_phase)
    Capybara.string(response.body)
  end

  def t_table(key, **options)
    I18n.t("adm.projekts.phases.mitmachbox_survey.table.#{key}", **options)
  end

  def row_for(prompt)
    page.find("tbody tr", text: prompt)
  end

  it "has one column for the question instead of type, required and option count columns" do
    headers = page.all("thead th").map { |th| th.text.strip }

    expect(headers).to include(t_table("number"), t_table("prompt"))
    expect(headers).to eq [t_table("order"), t_table("number"), t_table("prompt"), t_table("actions")]
  end

  it "numbers the questions and names type and required in the meta line" do
    row = row_for("Waren Sie schon im Park?")

    expect(row).to have_css("td", text: "1")
    expect(row.find("[data-mitmachbox-question-meta]")).to have_text "#{I18n.t("adm.projekts.mitmachbox.questions.question_types.single_choice")} · #{t_table("required_tag")}"
    expect(row_for("Was fehlt Ihnen?").find("[data-mitmachbox-question-meta]")).not_to have_text t_table("required_tag")
  end

  it "lists the answers with where each one leads" do
    options = row_for("Waren Sie schon im Park?").find("[data-mitmachbox-question-options]")

    expect(options.find("li", text: "Ja")).to have_text t_table("branch_to", number: 3)
    expect(options.find("li", text: "Ja")).to have_css("[title='#{t_table("branch_to_title", prompt: "Wie gefällt er Ihnen?")}']")
    expect(options.find("li", text: "Nein")).to have_text t_table("branch_end")
    expect(options.find("li", text: "Weiß nicht")).not_to have_text "→"
  end

  it "indents a question with a display condition and names the source by number" do
    conditional = row_for("Was fehlt Ihnen?").find("[data-mitmachbox-question]")

    expect(conditional[:class]).to include "pl-4"
    labels = [t_table("quoted", text: "Ja"), t_table("quoted", text: "Weiß nicht")]
               .join(t_table("condition_options_connector"))
    expect(conditional).to have_text t_table("condition_summary", number: 1, options: labels)
    expect(row_for("Waren Sie schon im Park?").find("[data-mitmachbox-question]")[:class]).not_to include "pl-4"
  end

  it "leaves out the answer keys on a scale whose labels are the numbers already" do
    options = row_for("Wie gefällt er Ihnen?").find("[data-mitmachbox-question-options]")

    expect(options).to have_css("li", count: 5)
    expect(options.first("li").text.split).to eq ["1"]
  end

  describe "the answers table when editing a question" do
    let(:edit_page) do
      get edit_adm_projekts_phase_mitmachbox_question_path(projekt_phase, 1)
      Capybara.string(response.body)
    end

    def t_options(key, **options)
      I18n.t("adm.projekts.mitmachbox.options.#{key}", **options)
    end

    def follow_up_for(label)
      edit_page.find("tbody tr", text: label).find("[data-mitmachbox-follow-up]")
    end

    it "names the target of a chosen follow-up by number with its prompt" do
      cell = follow_up_for("Ja")

      expect(cell).to have_text t_options("leads_to", number: 3)
      expect(cell).to have_text "Wie gefällt er Ihnen?"
    end

    it "says that an answer ends the survey" do
      cell = follow_up_for("Nein")

      expect(cell).to have_text t_options("leads_to_end")
      expect(cell).to have_text t_options("leads_to_end_chosen")
    end

    it "names the next question in the order when no follow-up is chosen" do
      expect(follow_up_for("Weiß nicht")).to have_text t_options("leads_to", number: 2)
      expect(follow_up_for("Weiß nicht")).to have_text t_options("leads_to_next", prompt: "Was fehlt Ihnen?")
    end

    it "shows the score column only for a rating scale" do
      expect(edit_page).not_to have_css("thead th", text: t_options("table.value"))
    end

    it "puts the question text field below its explanation, full width" do
      field = edit_page.find("input[name='question[prompt]']")

      expect(field.ancestor(".kern-col-md-10")).to be_present
    end
  end
end

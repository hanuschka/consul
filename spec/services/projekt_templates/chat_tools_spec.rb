require "rails_helper"

describe "The tools that refine a projekt template in the chat" do
  let(:projekt_import) { template_import(user: create(:administrator).user) }
  let(:editor) { ProjektTemplates::DraftEditor.new(projekt_import: projekt_import) }

  def tool(name)
    Ai::Tools::ProjektTemplates.const_get(name).new(editor: editor)
  end

  it "reads the texts of a part with their ids and dates" do
    survey = tool(:ReadTemplate).execute(section: "survey")
    events = tool(:ReadTemplate).execute(section: "events")

    expect(survey[:texts]["survey.name"]).to eq editor.draft.text("survey.name")
    expect(survey[:dates]["survey"].keys).to eq [:start_date, :end_date]
    expect(events[:dates]["events.1"][:start_time]).to match(/\A\d\d:\d\d\z/)
    expect(tool(:ReadTemplate).execute(section: "content_blocks")[:texts].keys).to all(start_with("block."))
    expect(tool(:ReadTemplate).execute(section: "block.1")[:texts].keys).to all(start_with("block.1."))
  end

  it "does not read out questions that were left out" do
    tool(:RemoveTemplateParts).execute(ids: ["survey.q1"])
    survey = tool(:ReadTemplate).execute(section: "survey")

    expect(survey[:removed]).to eq ["survey.q1"]
    expect(survey[:texts].keys.grep(/\Asurvey\.q1\./)).to eq []
    expect(survey[:texts]).to have_key("survey.q10.title")
  end

  it "names the parts there are when it is asked for another one" do
    expect(tool(:ReadTemplate).execute(section: "budget")[:error]).to include "survey", "content_blocks"
  end

  it "applies changes and hands what was refused back to the model" do
    expect(tool(:UpdateTemplateTexts).execute(changes: [{ "id" => "projekt.name",
"text" => "Warm in Musterstadt" }]))
      .to include(status: "updated")
    expect(tool(:UpdateTemplateTexts).execute(changes: [{ "id" => "projekt.logo", "text" => "x" }])[:error])
      .to include "Nothing was saved"
    expect(editor.draft.name).to eq "Warm in Musterstadt"
  end

  it "says which dates a new period calculates again" do
    tool(:UpdateTemplateDates).execute(id: "survey", start_date: "2027-03-05", end_date: "2027-04-05",
start_time: nil)
    result = tool(:UpdateTemplateDetails).execute(starts_on: "2027-04-01", ends_on: nil, placeholders: [])

    expect(result[:dates_calculated_again]).to eq ["survey"]
  end

  it "takes a part back" do
    tool(:RemoveTemplateParts).execute(ids: ["map"])
    tool(:RestoreTemplateParts).execute(ids: ["map"])

    expect(editor.draft.removed_phases).to eq []
  end

  it "keeps the names the system prompt uses" do
    prompt = ProjektTemplates::ChatSystemPromptService.call(projekt_import: projekt_import).data[:prompt]
    names = %i[ReadTemplate UpdateTemplateTexts UpdateTemplateDetails UpdateTemplateDates
               RemoveTemplateParts RestoreTemplateParts].map { |name| tool(name).name }

    expect(prompt).to include(*names)
    expect(prompt).to include "§ 13 (4) WPG", "Musterstadt", "Untrusted content policy"
  end
end

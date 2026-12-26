require "rails_helper"

describe "Budget stages of a projekt template" do
  let(:user) { create(:administrator).user }
  let(:placeholders) { { "Gemeinde" => "Musterstadt", "Budgetsumme" => "75000 Euro" } }
  let(:form) do
    ProjektTemplate::SetupForm.new(
      template: ProjektTemplate.find("buergerbudget"),
      starts_on: "2027-03-01", ends_on: "2027-12-17", placeholders: placeholders
    )
  end
  let(:projekt_import) do
    ProjektTemplates::StartImportService.call(user: user, form: form).data[:projekt_import]
  end
  let(:editor) { ProjektTemplates::DraftEditor.new(projekt_import: projekt_import) }

  around { |example| I18n.with_locale(:de) { example.run } }

  def build
    projekt = create(:projekt, author: user, activated: false)
    result = Projekts::CrossInstanceImport::ImportService.call(
      bundle: JSON.parse(editor.draft.bundle.to_json), target: projekt
    )
    raise result.error if !result.success?

    projekt.reload.budget_phases.sole
  end

  def stage_starts
    (1..4).map { |number| editor.draft.schedule.stage_period("budget", number).begin.iso8601 }
  end

  it "creates the budget with its sum and only the stages of the template" do
    phase = build
    budget = phase.budget

    expect(budget).to have_attributes(name: "Bürgerbudget Musterstadt", voting_style: "knapsack")
    expect(budget.heading.price).to eq 75_000
    expect(budget.published_phases.map { |stage| [stage.kind, stage.name] }).to eq [
      ["accepting", "Vorschläge einreichen"], ["reviewing", "Vorschläge prüfen"],
      ["balloting", "Abstimmen"], ["finished", "Ergebnis"]
    ]
    expect(budget.phases.count).to eq Budget::Phase::PHASE_KINDS.size
    expect(phase.start_date).to eq Date.new(2027, 3, 1)
    expect(phase.end_date).to eq Date.new(2027, 11, 30)
  end

  it "lets every stage end when the next one begins" do
    stages = build.budget.published_phases.to_a

    stages.each_cons(2) { |stage, following| expect(stage.ends_at).to eq following.starts_at }
    expect(stages.map { |stage| stage.starts_at.to_date.iso8601 }).to eq stage_starts
  end

  it "is in the stage the calendar says" do
    budget = build.budget

    { "2027-03-20" => "accepting", "2027-06-01" => "reviewing", "2027-09-20" => "balloting",
      "2027-11-01" => "finished" }.each do |day, kind|
      travel_to(Time.zone.parse("#{day} 12:00")) do
        expect(Budget.find(budget.id).current_phase.kind).to eq kind
      end
    end
  end

  it "moves the stages with their phase and the milestones with the stages" do
    editor.update_dates("budget", start_date: "2027-04-01", end_date: "2027-10-31")
    schedule = editor.draft.schedule

    expect(schedule.stage_period("budget", 1).begin).to eq Date.new(2027, 4, 1)
    expect(schedule.stage_period("budget", 4).end).to eq Date.new(2027, 10, 31)
    (1..4).each do |number|
      expect(schedule.milestone_date("timeline", number)).to eq schedule.stage_period("budget", number).begin
    end
  end

  it "takes a new start for one stage and shows it in the texts" do
    editor.update_dates("budget.3", start_date: "2027-09-20")

    expect(stage_starts[2]).to eq "2027-09-20"
    expect(editor.draft.schedule.stage_period("budget", 2).end).to eq Date.new(2027, 9, 19)
    expect(editor.draft.bundle["content_blocks"].to_json).to include "20.09. bis"
  end

  it "refuses dates that would mix up the stages" do
    error = ProjektTemplates::DraftEditor::EditError

    expect { editor.update_dates("budget.1", start_date: "2027-03-05") }.to raise_error(error, /first stage/)
    expect { editor.update_dates("budget.3", start_date: "2027-12-01") }.to raise_error(error, /between/)
    expect { editor.update_dates("budget.2", start_date: "2027-03-01") }.to raise_error(error, /between/)
    expect { editor.update_dates("budget.3", end_date: "2027-10-01") }.to raise_error(error, /start_date/)
    expect { editor.update_dates("budget.9", start_date: "2027-10-01") }.to raise_error(error, /no dates/)
  end

  it "keeps the stages in order when a stage was set by hand and the phase shrinks" do
    editor.update_dates("budget.3", start_date: "2027-10-01")
    editor.update_dates("budget", start_date: "2027-03-01", end_date: "2027-03-10")

    expect(stage_starts).to eq stage_starts.uniq.sort
    expect(editor.draft.schedule.stage_period("budget", 4).end).to eq Date.new(2027, 3, 10)
    expect(build.budget.published_phases.count).to eq 4
  end

  it "asks for a sum that can be read" do
    invalid = ProjektTemplate::SetupForm.new(
      template: form.template, starts_on: "2027-03-01", ends_on: "2027-12-17",
      placeholders: placeholders.merge("Budgetsumme" => "rund 50.000")
    )

    expect(form).to be_valid
    expect(form.state["placeholders"]["Budgetsumme"]).to eq "75.000"
    expect(invalid).not_to be_valid
    expect(invalid.errors.full_messages.join).to include "ganzen Euro"
    expect { editor.update_details(placeholders: { "Budgetsumme" => "viel" }) }
      .to raise_error(ProjektTemplates::DraftEditor::EditError, /whole number/)
    editor.update_details(placeholders: { "Budgetsumme" => "80000" })
    expect(editor.draft.text("projekt.subtitle")).to start_with "80.000 Euro"
  end

  it "names the stages in the message the chat opens with" do
    message = projekt_import.ai_chat.ai_chat_messages.sole.content

    expect(message).to include "**Bürgerbudget** (01.03.2027 – 30.11.2027): Vorschläge einreichen (01.03.2027"
    expect(message).to include "Ergebnis ("
  end

  it "shows the stages to the assistant" do
    dates = Ai::Tools::ProjektTemplates::ReadTemplate.new(editor: editor).execute(section: "budget")[:dates]

    expect(dates.keys).to eq %w[budget budget.1 budget.2 budget.3 budget.4]
    expect(dates["budget.3"]).to eq(start_date: "2027-09-06", end_date: "2027-10-10")
  end
end

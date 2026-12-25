require "rails_helper"

describe ProjektTemplates::DraftEditor do
  let(:projekt_import) { template_import(user: create(:administrator).user) }
  let(:message) do
 projekt_import.ai_chat.ai_chat_messages.create!(role: "assistant", status: "scheduled", content: "") end
  let(:journal) { ProjektImports::AiEditJournal.new(ai_chat_message: message) }
  let(:editor) { ProjektTemplates::DraftEditor.new(projekt_import: projekt_import, journal: journal) }

  def draft
    ProjektImport.find(projekt_import.id).template_draft
  end

  def refuse(message)
    raise_error(ProjektTemplates::DraftEditor::EditError, message)
  end

  describe "#update_texts" do
    it "stores the new wording and says so in the chat" do
      editor.update_texts("projekt.subtitle" => "Ihre Ideen für   warme Häuser")

      expect(draft.text("projekt.subtitle")).to eq "Ihre Ideen für warme Häuser"
      expect(ProjektImports::AiEditJournal.summarize(message.reload.tool_activity))
        .to eq [I18n.t("adm.projekts.templates.applied_edits.update_template_texts", count: 1)]
    end

    it "keeps an edited text in step with the municipality" do
      editor.update_texts("projekt.subtitle" => "Musterstadt plant die Wärme")
      editor.update_details(placeholders: { "Gemeinde" => "Beispielhausen" })

      expect(draft.text("projekt.subtitle")).to eq "Beispielhausen plant die Wärme"
    end

    it "forgets a change that restores the wording of the template" do
      original = draft.text("projekt.subtitle")
      editor.update_texts("projekt.subtitle" => "Etwas anderes")
      editor.update_texts("projekt.subtitle" => original)

      expect(draft.state["texts"]).to eq({})
    end

    it "refuses unknown ids, empty texts and questions that are too short, and saves nothing" do
      expect { editor.update_texts("projekt.subtitle" => "Neu", "survey.q99.title" => "Neu") }
        .to refuse(/no text with the id survey.q99.title/)
      expect { editor.update_texts("projekt.subtitle" => " ") }.to refuse(/must not be empty/)
      expect { editor.update_texts("survey.q1.title" => "Hm?") }.to refuse(/too short/)

      expect(draft.state["texts"]).to eq({})
      expect(message.reload.tool_activity).to eq []
    end
  end

  describe "#update_details" do
    it "changes the period and moves the phases along" do
      editor.update_details(starts_on: "2028-01-01", ends_on: "2028-12-31")

      expect(draft.starts_on).to eq Date.new(2028, 1, 1)
      expect(draft.phase_summaries.filter_map(&:period).flat_map do |period|
 [period.begin.year, period.end.year] end.uniq)
        .to eq [2028]
    end

    it "drops dates set by hand that lie outside of the new period" do
      editor.update_dates("survey", start_date: "2027-03-10", end_date: "2027-04-10")
      editor.update_dates("events.1", start_date: "2027-05-05")
      editor.update_details(starts_on: "2027-04-01")

      expect(draft.state["dates"].keys).to eq ["events.1"]
    end

    it "fills placeholders the form does not ask for" do
      name = (draft.open_placeholders - draft.template.fields.map(&:placeholder)).first
      editor.update_details(placeholders: { name => "Ein Wert" })

      expect(draft.open_placeholders).not_to include name
    end

    it "refuses unknown placeholders, brackets, an empty municipality and a period that runs backwards" do
      expect do
 editor.update_details(placeholders: { "Gibtesnicht" => "x" }) end.to refuse(/Unknown placeholders/)
      expect { editor.update_details(placeholders: { "Gemeinde" => "[Gemeinde]" }) }.to refuse(/brackets/)
      expect { editor.update_details(placeholders: { "Gemeinde" => "" }) }.to refuse(/must not be empty/)
      expect { editor.update_details(ends_on: "2027-02-01") }.to refuse(/after the start/)
      expect { editor.update_details(ends_on: "bald") }.to refuse(/not a date/)
    end
  end

  describe "#update_dates" do
    it "sets a phase, the time of an event and a milestone" do
      editor.update_dates("survey", end_date: "2027-05-15")
      editor.update_dates("events.1", start_time: "17:15")
      editor.update_dates("timeline.1", start_date: "2027-03-02")

      expect(draft.schedule.phase_period("survey").end).to eq Date.new(2027, 5, 15)
      expect(draft.schedule.event_period("events", 1).first.strftime("%H:%M")).to eq "17:15"
      expect(draft.schedule.milestone_date("timeline", 1)).to eq Date.new(2027, 3, 2)
    end

    it "keeps the day of an event when only its time changes afterwards" do
      editor.update_dates("events.1", start_date: "2027-05-05")
      editor.update_dates("events.1", start_time: "17:15")

      expect(draft.schedule.event_period("events", 1).first).to eq Time.zone.local(2027, 5, 5, 17, 15)
    end

    it "refuses dates outside of the projekt, reversed ones and parts without dates" do
      expect { editor.update_dates("survey", end_date: "2027-08-01") }.to refuse(/The projekt runs from/)
      expect { editor.update_dates("survey", start_date: "2027-05-01", end_date: "2027-04-01") }
        .to refuse(/end before it starts/)
      expect { editor.update_dates("events.1", start_time: "abends") }.to refuse(/18:30/)
      expect { editor.update_dates("events.9", start_date: "2027-05-05") }.to refuse(/no dates of its own/)
      expect { editor.update_dates("survey.q1", start_date: "2027-05-05") }.to refuse(/no dates of its own/)
    end

    it "says when the display of the draft plan gets too short" do
      editor.update_dates("statement", start_date: "2027-06-20", end_date: "2027-06-30")

      expect(draft.too_short_notice).to include draft.text("statement.name")
    end
  end

  describe "#remove and #restore" do
    it "leaves out a phase and a question and takes them back" do
      editor.remove(["map", "survey.q5"])

      expect(draft.phases.pluck("key")).not_to include "map"
      expect(draft.question_ids("survey")).not_to include "survey.q5"

      editor.restore(["map", "survey.q5"])

      expect(draft.phases.pluck("key")).to include "map"
      expect(draft.question_ids("survey")).to include "survey.q5"
    end

    it "names what was left out in the chat" do
      name = draft.text("map.name")
      editor.remove(["map"])

      expect(ProjektImports::AiEditJournal.summarize(message.reload.tool_activity).first).to include name
    end

    it "refuses to leave nothing usable behind" do
      template = draft.template
      answers = template.questions["survey.q1"]

      expect { editor.remove(template.phases.pluck("key")) }.to refuse(/At least one phase/)
      expect { editor.remove(template.questions.keys) }.to refuse(/Remove the phase survey instead/)
      expect { editor.remove(answers.drop(1)) }.to refuse(/Too little of survey.q1/)
      expect { editor.remove(["survey.q99"]) }.to refuse(/do not exist/)
    end
  end

  it "changes nothing while the projekt is being created" do
    projekt_import.update!(status: "submitting")

    expect { editor.remove(["map"]) }.to refuse(/being created right now/)
    expect(draft.removed_phases).to eq []
  end
end

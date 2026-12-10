require "rails_helper"

# The project summary reads the Mitmachbox phase from the aggregated stats
# (the stored row): numbers only, in one line, and no model call for a project
# without any participants, contributions or supports.
describe ProjektEvaluations::GenerateAiProjectSummary do
  let(:projekt) { create(:projekt) }
  let!(:phase) { create(:mitmachbox_phase, projekt: projekt, active: true, phase_tab_name: "Platzumfrage") }
  let(:evaluation) { projekt.create_projekt_evaluation!(status: :completed) }
  let(:chat) { instance_double(RubyLLM::Chat) }
  let(:prompts) { [] }
  let(:instructions) { [] }
  let(:stored_stats) do
    { "linked" => true, "published" => true, "survey_id" => 7, "responses_total" => 122, "responses_device" => 100,
      "responses_web" => 22, "places_count" => 3, "days_count" => 5, "languages_count" => 2, "open_text_count" => 9,
      "results" => {
        "responses_total" => 122,
        "channels" => [
          { "source" => "web", "location" => nil, "count" => 22 },
          { "source" => "device", "location" => "Rathaus", "count" => 60 },
          { "source" => "device", "location" => "Marktplatz", "count" => 30 },
          { "source" => "device", "location" => "Bibliothek", "count" => 10 }
        ],
        "languages" => [{ "language" => "de", "count" => 100 }, { "language" => "en", "count" => 22 }],
        "questions" => [
          { "id" => 1, "prompt" => "Wie gefällt Ihnen der Platz?", "question_type" => "single_choice",
            "answered" => 120, "reached" => 122, "open_answer_count" => 4,
            "options" => [{ "label" => "Gut", "count" => 90 }, { "label" => "Geht so", "count" => 30 }] },
          { "id" => 2, "prompt" => "Was fehlt?", "question_type" => "single_choice", "answered" => 80,
            "reached" => 122, "open_answer_count" => 5, "options" => [] }
        ]
      },
      "report" => {
        "open_answer_wordclouds" => [
          { "question_id" => 2, "wordcloud" => { "words" => [{ "word" => "ZAUBERWORT", "count" => 3 }] } }
        ]
      },
      "free_text_leak" => "GEHEIMER FREITEXT" }
  end
  let(:stats) { ProjektEvaluations::AggregateStatistics.call(projekt.reload) }
  let(:summary) { described_class.call(projekt, stats) }

  def store(stats_hash)
    phase.projekt_phase_evaluation.update!(data: { "stats" => stats_hash })
  end

  before do
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :completed, data: { "stats" => stored_stats }
    )
    allow(chat).to receive(:with_instructions) do |text|
      instructions << text
      chat
    end
    allow(chat).to receive(:ask) do |prompt|
      prompts << prompt
      RubyLLM::Message.new(role: :assistant, content: "Zusammenfassung des Projekts.")
    end
    allow(Ai::RubyLlmFactory).to receive(:chat).and_return(chat)
  end

  it "gives a Mitmachbox-only project a summary whose prompt names 122 Antworten, 3 Orte" do
    expect(summary).to eq("Zusammenfassung des Projekts.")

    prompt = prompts.first
    expect(prompt).to include("Platzumfrage (MitmachboxPhase): 122 Antworten, 100 an der Mitmachbox, 22 online, 3 Orte")
    expect(prompt).to include("5 Tage mit Antworten, 2 Fragen, 2 Sprachen")
    expect(prompt).to include("- 122 participants")
    expect(prompt).to include("anonymous survey answers, not registered participants")
  end

  it "counts only Mitmachbox locations as places, not Online" do
    stored_stats["results"]["channels"].reject! { |channel| channel["location"] == "Bibliothek" }
    store(stored_stats)

    summary

    expect(prompts.first).to include("2 Orte")
  end

  it "makes no model call and returns nil when participants, contributions and supports are all 0" do
    stored_stats.merge!("responses_total" => 0, "open_text_count" => 0)
    stored_stats["results"].merge!("responses_total" => 0, "channels" => [])
    store(stored_stats)

    expect(summary).to be_nil
    expect(Ai::RubyLlmFactory).not_to have_received(:chat)
  end

  it "makes no model call for a project without any phase data" do
    stats = { totals: { total_participants: 0, total_contributions: 0, total_supports: 0, phases_count: 0 },
              phases: [] }

    expect(described_class.call(projekt, stats)).to be_nil
    expect(Ai::RubyLlmFactory).not_to have_received(:chat)
  end

  it "puts no wordcloud word, free text, unknown key or survey id into the project prompt" do
    summary

    prompt = prompts.first
    expect(prompt).not_to include("ZAUBERWORT")
    expect(prompt).not_to include("GEHEIMER FREITEXT")
    expect(prompt).not_to include("Wie gefällt Ihnen der Platz?")
    expect(prompt).not_to include("survey_id")
    expect(instructions.join).not_to include("ZAUBERWORT")
  end

  it "leaves the Mitmachbox line out for stats that are unpublished or unlinked, and still asks for the rest" do
    create(:proposal_phase, projekt: projekt, active: true, phase_tab_name: "Ideen")
    store("linked" => true, "published" => false, "responses_total" => 0)
    stats = ProjektEvaluations::AggregateStatistics.call(projekt.reload)
    stats[:phases].find { |entry| entry[:phase_type].include?("Proposal") }[:stats][:proposals_count] = 4
    stats[:totals][:total_contributions] = 4

    described_class.call(projekt, stats)

    expect(prompts.first).to include("Ideen (ProposalPhase): 4 proposals")
    expect(prompts.first).not_to include("MitmachboxPhase")
    expect(prompts.first).not_to include("Antworten")
  end

  it "reads a Mitmachbox entry with a missing, empty or odd stats key and still reaches the model" do
    allow(Rails.logger).to receive(:error)

    [nil, {}, "x", { responses_total: 5 }].each do |odd|
      entry = { phase_title: "Umfrage", phase_type: "ProjektPhase::MitmachboxPhase", stats: odd }
      odd_stats = { totals: { total_participants: 5, total_contributions: 0, total_supports: 0, phases_count: 1 },
                    phases: [entry] }

      expect(described_class.call(projekt, odd_stats)).to eq("Zusammenfassung des Projekts.")
    end

    expect(prompts.size).to eq(4)
    expect(prompts.join).not_to include("Antworten")
    expect(Rails.logger).not_to have_received(:error)
  end

  it "logs a failed model call by its class only" do
    allow(Rails.logger).to receive(:error)
    allow(chat).to receive(:ask).and_raise(ArgumentError, "GEHEIMER FREITEXT im Prompt")

    expect(summary).to be_nil

    expect(Rails.logger).to have_received(:error).with(include("ArgumentError"))
    expect(Rails.logger).not_to have_received(:error).with(include("GEHEIMER FREITEXT"))
  end

  it "builds the same phase lines as before for a project without a Mitmachbox phase" do
    other = create(:projekt)
    create(:proposal_phase, projekt: other, active: true, phase_tab_name: "Ideen")
    other_stats = { totals: { total_participants: 3, total_contributions: 4, total_supports: 5, phases_count: 1 },
                    phases: [{ phase_title: "Ideen", phase_type: "ProjektPhase::ProposalPhase",
                               stats: { proposals_count: 4, supports_count: 5 } }] }

    described_class.call(other, other_stats)

    expect(prompts.first).to include("Phases:\n- Ideen (ProposalPhase): 4 proposals, 5 supports\n")
    expect(prompts.first).not_to include("anonymous")
  end
end

require "rails_helper"

describe Press::DraftTextJob do
  let(:projekt) { create(:projekt) }
  let!(:evaluation) do
    projekt.create_projekt_evaluation!(
      status: :completed, generated_at: Time.current, data: { "totals" => { "total_participants" => 12 } }
    )
  end
  let!(:phase) do
    phase = create(:proposal_phase, projekt: projekt, active: true, given_order: 1, phase_tab_name: "Ideen",
                                    start_date: Date.new(2026, 10, 12), end_date: Date.new(2026, 11, 2))
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :completed,
      data: { "phase_id" => phase.id, "phase_type" => phase.type, "phase_title" => phase.title,
              "stats" => { "proposals_count" => 57 } }
    )
    phase
  end
  let(:content) { Press::Content.new(projekt) }
  let(:chat) { instance_double(RubyLLM::Chat) }
  let(:answer) { "a" * 2000 }
  let(:run_id) { "run-1" }

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(false)
    set_setting("org_name", "Stadt Beispiel")
    allow(chat).to receive_messages(with_schema: chat, with_instructions: chat)
    allow(chat).to receive(:ask) { RubyLLM::Message.new(role: :assistant, content: { "text" => answer }.to_json) }
    allow(Ai::RubyLlmFactory).to receive(:chat).and_return(chat)
    content.start_text!("press_release", run_id)
  end

  def run(kind: "press_release", id: run_id, user_id: nil)
    described_class.perform_now(projekt.id, kind, id, user_id)
  end

  def entry(kind = "press_release")
    Press::Content.new(projekt).text_entry(kind)
  end

  it "has the job run time of the other AI jobs" do
    expect(described_class.max_run_time).to eq Ai::Settings::JOB_MAX_RUN_TIME
  end

  it "turns running into done with the result" do
    run

    expect(entry).to include("status" => "done", "text" => answer, "unverified" => [], "edited_at" => nil)
    expect(entry["generated_at"]).to be_present
    expect(entry).not_to have_key("run_id")
    expect(Ai::RubyLlmFactory).to have_received(:chat).with(feature: "press.press_release")
  end

  it "stores the phases and the facts the draft used, even if the selection changes during the run" do
    other = create(:budget_phase, projekt: projekt, active: true, given_order: 2, phase_tab_name: "Abstimmung")
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: other, status: :completed,
      data: { "phase_id" => other.id, "phase_type" => other.type, "phase_title" => other.title,
              "stats" => { "investments_count" => 8 } }
    )
    content.select_phases!([phase.id])
    allow(chat).to receive(:ask) do
      Press::Content.new(projekt).select_phases!([other.id])
      RubyLLM::Message.new(role: :assistant, content: { "text" => answer }.to_json)
    end

    run

    expect(entry["phase_ids"]).to eq [phase.id]
    expect(entry["facts"]["phasen"].map { |facts| facts["phase"] }).to eq [phase.title]
    expect(entry["facts"]["organisation"]).to eq "Stadt Beispiel"
  end

  it "marks the draft's own flags" do
    allow(chat).to receive(:ask) do
      RubyLLM::Message.new(role: :assistant, content: { "text" => "Es waren 73 %. #{'a' * 2000}" }.to_json)
    end

    run

    expect(entry["unverified"]).to eq ["text"]
  end

  it "uses the user for platform reads" do
    allow(Press::Content).to receive(:new).and_call_original
    user = create(:user)

    run(user_id: user.id)

    expect(Press::Content).to have_received(:new).with(projekt, acting_user: user)
  end

  [
    ["a provider error", -> { raise RubyLLM::Error, "provider down" }],
    ["a timeout", -> { raise Timeout::Error, "execution expired" }],
    ["an unexpected error", -> { raise NoMethodError, "boom" }]
  ].each do |label, failure|
    it "ends as failed on #{label} without raising" do
      allow(chat).to receive(:ask) { instance_exec(&failure) }

      expect { run }.not_to raise_error

      expect(entry).to include("status" => "failed")
      expect(entry).not_to have_key("run_id")
    end
  end

  it "ends as failed on an answer that is no JSON" do
    allow(chat).to receive(:ask).and_return(RubyLLM::Message.new(role: :assistant, content: "plain words"))

    run

    expect(entry["status"]).to eq "failed"
  end

  it "ends as failed on an empty text" do
    allow(chat).to receive(:ask) { RubyLLM::Message.new(role: :assistant, content: { "text" => " " }.to_json) }

    run

    expect(entry["status"]).to eq "failed"
    expect(entry).not_to have_key("text")
  end

  it "keeps the earlier text when the new run fails" do
    run
    content.start_text!("press_release", "run-2")
    allow(chat).to receive(:ask).and_raise(RuntimeError, "down")

    run(id: "run-2")

    expect(entry).to include("status" => "failed", "text" => answer)
  end

  it "does not write the result of an older run over a newer one" do
    content.save_text!("press_release", "Eigener Text", unverified: [])
    content.start_text!("press_release", "run-2")

    run(id: run_id)

    expect(entry).to include("status" => "running", "run_id" => "run-2", "text" => "Eigener Text")
    expect(chat).not_to have_received(:ask)
  end

  it "does not let the failure of an older run end a newer one" do
    allow(chat).to receive(:ask) do
      Press::Content.new(projekt).save_text!("press_release", "Eigener Text", unverified: [])
      Press::Content.new(projekt).start_text!("press_release", "run-2")
      raise RuntimeError, "down"
    end

    run

    expect(entry).to include("status" => "running", "run_id" => "run-2")
  end

  it "does not overwrite an edit that ended the run while the model worked" do
    allow(chat).to receive(:ask) do
      Press::Content.new(projekt).save_text!("press_release", "Mein Text", unverified: [])
      RubyLLM::Message.new(role: :assistant, content: { "text" => answer }.to_json)
    end

    run

    expect(entry).to include("status" => "done", "text" => "Mein Text")
    expect(entry["edited_at"]).to be_present
  end

  it "keeps the other kinds when two kinds finish one after the other" do
    content.start_text!("amtsblatt", "run-x")
    allow(chat).to receive(:ask) do
      RubyLLM::Message.new(role: :assistant, content: { "text" => "b" * 1000 }.to_json)
    end

    run
    run(kind: "amtsblatt", id: "run-x")

    expect(entry("press_release")).to include("status" => "done")
    expect(entry("amtsblatt")).to include("status" => "done", "text" => "b" * 1000)
  end

  it "does nothing for a project that no longer exists" do
    expect { described_class.perform_now(0, "press_release", run_id, nil) }.not_to raise_error
    expect(chat).not_to have_received(:ask)
  end

  it "does nothing for a kind that was never started" do
    run(kind: "social_post", id: "run-9")

    expect(entry("social_post")).to be_nil
    expect(chat).not_to have_received(:ask)
  end
end

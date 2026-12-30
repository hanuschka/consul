require "rails_helper"

# Summary, tone, AI question and poll analysis get whole texts as well.
describe "Texts sent for the AI analysis" do
  let(:prompts) { [] }
  let(:chat) { instance_double(RubyLLM::Chat) }
  let(:long_text) { "<p>#{"Einleitung ohne Anliegen. " * 45}</p><p>Bitte einen Zebrastreifen.</p>" }
  let(:long_comment) { "#{"Vorrede ohne Anliegen. " * 30}Bitte mehr Licht." }

  before do
    Setting["comments_body_max_length"] = 5000
    allow(chat).to receive_messages(with_instructions: chat, with_schema: chat)
    allow(chat).to receive(:ask) do |prompt|
      prompts << prompt
      RubyLLM::Message.new(role: :assistant, content: "Antwort")
    end
    allow(Ai::RubyLlmFactory).to receive(:chat).and_return(chat)
    response = double(parsed_response: { "consul_ai_prompt" => { "prompt" => "Answer." } })
    allow(DtApi::Client).to receive(:new).and_return(double(consul_ai_prompts: double(get: response)))
  end

  context "with a proposal phase" do
    let(:phase) { create(:proposal_phase) }

    before do
      proposal = create(:proposal, projekt_phase: phase, description: long_text)
      create(:comment, commentable: proposal, body: long_comment)
    end

    it "sends whole texts for the summary and both tones" do
      AiAnalytics::ProjektPhaseSummary.call(phase)

      expect(prompts.size).to eq(3)
      expect(prompts.first(2)).to all(include("Bitte einen Zebrastreifen."))
      expect(prompts.last).to include("Bitte mehr Licht.")
      expect(prompts.join).not_to include("<p>")
    end

    it "says when comments were shortened" do
      stub_const("AiAnalytics::ContributionTexts::MAX_TOTAL", 100)

      expect(AiAnalytics::ProjektPhaseSummary.call(phase)[:shortened_comments]).to eq(count: 1, limit: 100)
    end

    it "sends whole texts for a question to the AI" do
      question = phase.stat_questions.create!(question: "Was fehlt?", status: :pending)

      AiAnalytics::ProjektPhaseStatQuestion.call(question)

      expect(question.reload).to be_completed
      expect(prompts.first).to include("Bitte einen Zebrastreifen.", "Bitte mehr Licht.")
    end
  end

  it "sends whole comments of a comment phase" do
    phase = create(:comment_phase)
    create(:comment, commentable: phase, body: long_comment)
    question = phase.stat_questions.create!(question: "Was fehlt?", status: :pending)

    AiAnalytics::ProjektPhaseSummary.call(phase)
    AiAnalytics::ProjektPhaseStatQuestion.call(question)

    expect(prompts.size).to eq(3)
    expect(prompts).to all(include("Bitte mehr Licht."))
  end

  it "sends whole comments of a poll" do
    poll = create(:poll)
    create(:comment, commentable: poll, body: long_comment)
    base = AiAnalytics::Polls::Base.new(poll, prompt: "", stat_key: "report", output_schema: {})

    expect(base.send(:formatted_comments)).to include("Bitte mehr Licht.")
  end
end

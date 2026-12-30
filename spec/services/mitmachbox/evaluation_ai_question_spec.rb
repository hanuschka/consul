require "rails_helper"

# The administrator's question to a Mitmachbox phase: answered from the stored
# numbers only, stored as escaped paragraphs, failures never raise.
describe Mitmachbox::EvaluationAiQuestion do
  let(:projekt) { create(:projekt) }
  let(:phase) { create(:mitmachbox_phase, projekt: projekt, phase_tab_name: "Platzumfrage") }
  let(:stats) do
    { "linked" => true, "published" => true, "responses_total" => 122, "responses_device" => 100,
      "responses_web" => 22, "days_count" => 6,
      "results" => {
        "channels" => [{ "source" => "device", "location" => "Rathaus", "count" => 100 }],
        "wordcloud" => [{ "text" => "Schlagbaumwort", "count" => 7 }],
        "questions" => [
          { "id" => 1, "prompt" => "Wie gefällt Ihnen der Platz?", "question_type" => "single_choice",
            "answered" => 122, "reached" => 122, "open_answer_count" => 3,
            "options" => [{ "label" => "Gut", "count" => 98 }, { "label" => "Schlecht", "count" => 24 }] }
        ]
      } }
  end
  let(:stat_question) { phase.stat_questions.create!(question: "Wie viele fanden den Platz gut?", status: :pending) }
  let(:chat) { instance_double(RubyLLM::Chat) }
  let(:answers) { [] }
  let(:asked) { [] }

  around { |example| I18n.with_locale(:de) { example.run } }

  before do
    allow(chat).to receive(:with_instructions).and_return(chat)
    allow(chat).to receive(:ask) do |prompt|
      asked << prompt
      answer = answers.shift || raise("no more answers")
      raise answer if answer.is_a?(Exception)

      RubyLLM::Message.new(role: :assistant, content: answer.to_json)
    end
    allow(::Ai::RubyLlmFactory).to receive(:chat_with_json_output).and_return(chat)
    allow(Rails.logger).to receive(:warn)
    store_stats(stats)
  end

  def store_stats(stats_hash)
    projekt.create_projekt_evaluation!(status: :completed, generated_at: Time.current)
           .projekt_phase_evaluations.create!(
             projekt_phase: phase, status: :completed, generated_at: Time.current,
             data: { "phase_id" => phase.id, "stats" => stats_hash }
           )
  end

  it "books usage under mitmachbox.phase_stat_question" do
    expect(described_class::FEATURE).to eq("mitmachbox.phase_stat_question")
  end

  it "answers from the stored stats and stores escaped paragraphs" do
    answers << { "answer" => "<script>alert(1)</script> <strong>98 von 122</strong> fanden den Platz gut.\n\nDas sind 80 %." }

    described_class.new(stat_question).call

    stat_question.reload
    expect(stat_question).to be_completed
    expect(stat_question.answer).to eq(
      "<p>&lt;script&gt;alert(1)&lt;/script&gt; &lt;strong&gt;98 von 122&lt;/strong&gt; fanden den Platz gut.</p>\n" \
      "<p>Das sind 80 %.</p>"
    )
    expect(asked.first).to include("Wie viele fanden den Platz gut?")
    expect(::Ai::RubyLlmFactory).to have_received(:chat_with_json_output)
      .with(anything, feature: "mitmachbox.phase_stat_question", request_timeout: 120)
  end

  it "appends the flag paragraph when a number stays unbacked" do
    unbacked = { "answer" => "Es waren 777 Personen." }
    answers << unbacked << unbacked

    described_class.new(stat_question).call

    stat_question.reload
    expect(stat_question).to be_completed
    expect(stat_question.answer).to eq("<p>Es waren 777 Personen.</p>\n<p>Zahl nicht belegt, bitte prüfen.</p>")
  end

  it "stores the not-answerable sentence as the answer" do
    answers << { "answer" => described_class::NOT_ANSWERABLE }

    described_class.new(stat_question).call

    expect(stat_question.reload.answer).to eq("<p>Dazu hat die Umfrage keine Daten.</p>")
  end

  it "fails with 'Für diese Phase liegen noch keine Antworten vor.' without asking the model when there are no stats" do
    phase.projekt_phase_evaluation.update!(data: { "phase_id" => phase.id, "stats" => { "linked" => false } })

    described_class.new(stat_question).call

    stat_question.reload
    expect(stat_question).to be_failed
    expect(stat_question.answer).to eq("Für diese Phase liegen noch keine Antworten vor.")
    expect(::Ai::RubyLlmFactory).not_to have_received(:chat_with_json_output)
  end

  it "fails without asking the model when the phase has no stored evaluation" do
    phase.projekt_phase_evaluation.destroy!
    phase.reload

    described_class.new(stat_question).call

    expect(stat_question.reload).to be_failed
    expect(::Ai::RubyLlmFactory).not_to have_received(:chat_with_json_output)
  end

  it "fails with the generic message and logs only the class when the model raises" do
    answers << RuntimeError.new("echoed prompt: Schlagbaumwort")

    described_class.new(stat_question).call

    stat_question.reload
    expect(stat_question).to be_failed
    expect(stat_question.answer).to eq(I18n.t("custom.participation_stats.ai_question.error"))
    expect(Rails.logger).to have_received(:warn).with("[Mitmachbox AI] mitmachbox.phase_stat_question failed: RuntimeError")
    expect(Rails.logger).not_to have_received(:warn).with(/echoed prompt/)
  end

  it "fails with the generic message when the model answers with nothing" do
    answers << { "answer" => "  " }

    described_class.new(stat_question).call

    expect(stat_question.reload).to be_failed
    expect(stat_question.answer).to eq(I18n.t("custom.participation_stats.ai_question.error"))
  end

  describe "with stored themes of the free texts" do
    let(:themes) do
      { "generated_at" => "2026-11-30T10:00:00Z", "tone" => "Sehr kritisch",
        "questions" => [{ "question_id" => 1, "prompt" => "Was fehlt am Platz?", "total" => 40, "analysed" => 31,
                          "themes" => [{ "title" => "Mehr Sitzplätze", "summary" => "Geheimzusammenfassung", "count" => 19 }] }] }
    end

    before do
      allow(::Ai::Settings).to receive(:ai_available?).and_return(true)
      phase.settings.find_by(key: "feature.mitmachbox.ai_open_answers").update!(value: "active")
      row = phase.projekt_phase_evaluation
      row.update!(data: row.data.merge("open_answer_themes" => themes))
    end

    it "answers from theme titles and counts stored on the row" do
      answers << { "answer" => "19 Personen nennen mehr Sitzplätze." }

      described_class.new(phase.stat_questions.create!(question: "Was fehlt?", status: :pending)).call

      question = phase.stat_questions.last.reload
      expect(question).to be_completed
      expect(question.answer).to eq("<p>19 Personen nennen mehr Sitzplätze.</p>")
      expect(asked.first).to include("Mehr Sitzplätze")
      expect(asked.join).not_to include("Geheimzusammenfassung", "Sehr kritisch")
    end

    it "sends no themes when the switch is off" do
      phase.settings.find_by(key: "feature.mitmachbox.ai_open_answers").update!(value: "")
      answers << { "answer" => "98 von 122." }

      described_class.new(phase.stat_questions.create!(question: "Was fehlt?", status: :pending)).call

      expect(asked.join).not_to include("Mehr Sitzplätze")
    end
  end


  it "puts no wordcloud word into the prompt" do
    answers << { "answer" => "98 von 122." }

    described_class.new(stat_question).call

    expect(asked.join).not_to include("Schlagbaumwort")
  end
end

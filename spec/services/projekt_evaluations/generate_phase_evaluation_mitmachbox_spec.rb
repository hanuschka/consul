require "rails_helper"
require "mitmachbox/error"

# A Mitmachbox phase gets stored stats; with the AI on it also gets key
# findings and a short summary from the numbers, but no ai_stats and no
# evaluation_summary. Without the AI its row is as before. The project summary
# gets its totals.
describe ProjektEvaluations::GeneratePhaseEvaluation do
  let(:projekt) { create(:projekt) }
  let!(:phase) { create(:mitmachbox_phase, projekt: projekt, active: true) }
  let(:evaluation) { projekt.create_projekt_evaluation!(status: :pending) }
  let(:row) { evaluation.projekt_phase_evaluations.create!(projekt_phase: phase, status: :pending) }
  let(:stats) do
    { linked: true, published: true, survey_id: 7, responses_total: 40, responses_device: 30, responses_web: 10,
      places_count: 2, days_count: 3, languages_count: 2, open_text_count: 7 }
  end

  let(:findings) do
    [{ "label" => "Zufriedenheit", "title" => "Der Platz gefällt", "body" => "30 von 40", "sentiment" => "positive",
       "references" => [] }]
  end
  let(:summary) { [{ "heading" => "Beteiligung", "body" => "40 Antworten." }] }
  let(:findings_service) { instance_double(Mitmachbox::EvaluationAiFindings, call: findings) }
  let(:summary_service) { instance_double(Mitmachbox::EvaluationAiSummary, call: summary) }

  before do
    allow(Mitmachbox::EvaluationStats).to receive(:call).and_return(stats)
    allow(Ai::Settings).to receive(:ai_available?).and_return(true)
    allow(Mitmachbox::EvaluationAiFindings).to receive(:new).and_return(findings_service)
    allow(Mitmachbox::EvaluationAiSummary).to receive(:new).and_return(summary_service)
    allow(ProjektEvaluations::GeneratePhaseKeyFindings).to receive(:call).and_return(["x"])
    allow(ProjektEvaluations::GeneratePhaseShortSummary).to receive(:call).and_return("x")
    allow(ProjektEvaluations::GenerateProposalPhaseSummary).to receive(:call).and_return("x")
    allow(ProjektEvaluations::GenerateVotingPhaseSummary).to receive(:call).and_return("x")
    allow(AiAnalytics::ProjektPhaseStatsRefresh).to receive(:perform_now)
  end

  describe ".call" do
    it "completes the row with the stats" do
      described_class.call(row)

      row.reload
      expect(row).to be_completed
      expect(row.generated_at).to be_present
      expect(row.data["phase_type"]).to eq("ProjektPhase::MitmachboxPhase")
      expect(row.data["stats"]["responses_total"]).to eq(40)
      expect(row.data["stats"]["open_text_count"]).to eq(7)
    end

    it "stores key_findings, short_summary and ai_generated_at, and no ai_stats or evaluation_summary, when the AI is available" do
      described_class.call(row)

      data = row.reload.data
      expect(data["key_findings"]).to eq(findings)
      expect(data["short_summary"]).to eq(summary)
      expect(data["ai_generated_at"]).to be_present
      expect(data.keys).not_to include("ai_stats", "ai_stats_refreshed_at", "evaluation_summary")
      expect(Mitmachbox::EvaluationAiFindings).to have_received(:new).with(phase, hash_including(responses_total: 40), themes: nil)
      expect(Mitmachbox::EvaluationAiSummary).to have_received(:new).with(phase, hash_including(responses_total: 40), themes: nil)
    end

    it "uses none of the other phases' AI services" do
      described_class.call(row)

      expect(ProjektEvaluations::GeneratePhaseKeyFindings).not_to have_received(:call)
      expect(ProjektEvaluations::GeneratePhaseShortSummary).not_to have_received(:call)
      expect(ProjektEvaluations::GenerateProposalPhaseSummary).not_to have_received(:call)
      expect(AiAnalytics::ProjektPhaseStatsRefresh).not_to have_received(:perform_now)
    end

    it "keeps the earlier key_findings when the findings call returns nil" do
      row.update!(data: { "key_findings" => [{ "title" => "Alt" }], "short_summary" => [{ "body" => "Alt" }] })
      allow(findings_service).to receive(:call).and_return(nil)

      described_class.call(row)

      data = row.reload.data
      expect(row).to be_completed
      expect(data["key_findings"]).to eq([{ "title" => "Alt" }])
      expect(data["short_summary"]).to eq(summary)
      expect(data["ai_generated_at"]).to be_present
      expect(data["stats"]["responses_total"]).to eq(40)
    end

    it "keeps both earlier values and sets no ai_generated_at when both calls return nil" do
      row.update!(data: { "key_findings" => [{ "title" => "Alt" }], "short_summary" => [{ "body" => "Alt" }],
                          "ai_generated_at" => "2026-11-01T08:00:00Z" })
      allow(findings_service).to receive(:call).and_return(nil)
      allow(summary_service).to receive(:call).and_return(nil)

      described_class.call(row)

      data = row.reload.data
      expect(row).to be_completed
      expect(data["key_findings"]).to eq([{ "title" => "Alt" }])
      expect(data["short_summary"]).to eq([{ "body" => "Alt" }])
      expect(data["ai_generated_at"]).to eq("2026-11-01T08:00:00Z")
      expect(data["stats"]["responses_total"]).to eq(40)
    end

    it "stores no AI keys at all when both calls return nil and the row had none" do
      allow(findings_service).to receive(:call).and_return(nil)
      allow(summary_service).to receive(:call).and_return(nil)

      described_class.call(row)

      expect(row.reload.data.keys).not_to include("key_findings", "short_summary", "ai_generated_at")
    end

    context "without AI" do
      before { allow(Ai::Settings).to receive(:ai_available?).and_return(false) }

      it "builds no AI keys when the AI is unavailable" do
        described_class.call(row)

        expect(Mitmachbox::EvaluationAiFindings).not_to have_received(:new)
        expect(Mitmachbox::EvaluationAiSummary).not_to have_received(:new)
        expect(row.reload.data.keys).not_to include(*ProjektEvaluations::GeneratePhaseEvaluation::AI_DATA_KEYS.map(&:to_s))
      end

      it "keeps the AI keys the row already carries" do
        row.update!(data: { "short_summary" => "Alt" })

        described_class.call(row)

        expect(row.reload.data["short_summary"]).to eq("Alt")
      end
    end

    it "stores a phase without a survey as unlinked" do
      allow(Mitmachbox::EvaluationStats).to receive(:call).and_return(linked: false, responses_total: 0)

      described_class.call(row)

      expect(row.reload).to be_completed
      expect(row.data["stats"]).to eq("linked" => false, "responses_total" => 0)
    end

    it "marks the row failed and raises when the platform fails" do
      allow(Mitmachbox::EvaluationStats).to receive(:call).and_raise(Mitmachbox::ConnectionError.new("down"))

      expect { described_class.call(row) }.to raise_error(Mitmachbox::ConnectionError)
      expect(row.reload).to be_failed
    end
  end

  describe ".regenerate_ai_stats" do
    let(:stored_stats) { stats.stringify_keys }

    before do
      row.update!(status: :completed, generated_at: 1.day.ago,
                  data: { "phase_type" => "ProjektPhase::MitmachboxPhase", "stats" => stored_stats,
                          "key_findings" => [{ "title" => "Alt" }] })
    end

    it "builds from the stored stats without calling the platform" do
      described_class.regenerate_ai_stats(row)

      data = row.reload.data
      expect(row).to be_completed
      expect(row.generated_at).to be > 1.hour.ago
      expect(data["key_findings"]).to eq(findings)
      expect(data["short_summary"]).to eq(summary)
      expect(data["ai_generated_at"]).to be_present
      expect(data["stats"]).to eq(stored_stats.deep_stringify_keys)
      expect(data["phase_type"]).to eq("ProjektPhase::MitmachboxPhase")
      expect(Mitmachbox::EvaluationStats).not_to have_received(:call)
      expect(Mitmachbox::EvaluationAiFindings).to have_received(:new).with(phase, hash_including(responses_total: 40), themes: nil)
      expect(AiAnalytics::ProjektPhaseStatsRefresh).not_to have_received(:perform_now)
    end

    it "does not aggregate the phase live" do
      allow(ProjektEvaluations::AggregateStatistics).to receive(:new).and_call_original

      described_class.regenerate_ai_stats(row)

      expect(ProjektEvaluations::AggregateStatistics).not_to have_received(:new)
    end

    it "keeps the earlier key_findings when the findings call returns nil" do
      allow(findings_service).to receive(:call).and_return(nil)

      described_class.regenerate_ai_stats(row)

      expect(row.reload).to be_completed
      expect(row.data["key_findings"]).to eq([{ "title" => "Alt" }])
      expect(row.data["short_summary"]).to eq(summary)
    end

    it "gives the row back its status and raises when building fails" do
      allow(findings_service).to receive(:call).and_raise(ActiveRecord::StatementInvalid, "boom")

      expect { described_class.regenerate_ai_stats(row) }.to raise_error(ActiveRecord::StatementInvalid)

      expect(row.reload).to be_completed
      expect(row.data["key_findings"]).to eq([{ "title" => "Alt" }])
    end

    it "gives a stuck processing row the completed state when building fails" do
      row.update!(status: :processing)
      allow(summary_service).to receive(:call).and_raise(ActiveRecord::StatementInvalid, "boom")

      expect { described_class.regenerate_ai_stats(row) }.to raise_error(ActiveRecord::StatementInvalid)

      expect(row.reload).to be_completed
    end

    it "logs a failure of the build by its class only when the platform is named" do
      allow(Rails.logger).to receive(:error)
      allow(findings_service).to receive(:call).and_raise(Mitmachbox::ApiError.new(api_message: "Max Mustermann"))

      expect { described_class.regenerate_ai_stats(row) }.to raise_error(Mitmachbox::ApiError)

      expect(Rails.logger).to have_received(:error).with(include("Mitmachbox::ApiError"))
      expect(Rails.logger).not_to have_received(:error).with(include("Max Mustermann"))
    end

    it "logs a failure of the build by its class only when the error is not the platform's" do
      allow(Rails.logger).to receive(:error)
      allow(findings_service).to receive(:call).and_raise(ArgumentError.new("Max Mustermann"))

      expect { described_class.regenerate_ai_stats(row) }.to raise_error(ArgumentError)

      expect(Rails.logger).to have_received(:error).with(include("ArgumentError"))
      expect(Rails.logger).not_to have_received(:error).with(include("Max Mustermann"))
    end

    context "without AI" do
      before { allow(Ai::Settings).to receive(:ai_available?).and_return(false) }

      it "leaves a completed row unchanged" do
        before_data = row.reload.data.deep_dup

        described_class.regenerate_ai_stats(row)

        expect(row.reload.data).to eq(before_data)
        expect(row).to be_completed
        expect(Mitmachbox::EvaluationAiFindings).not_to have_received(:new)
      end

      it "gives a stuck processing row with data back its completed state" do
        row.update!(status: :processing, data: { "stats" => { "responses_total" => 1 } })

        described_class.regenerate_ai_stats(row)

        expect(row.reload).to be_completed
        expect(row.data["stats"]["responses_total"]).to eq(1)
      end

      it "gives a stuck processing row without data back its pending state" do
        row.update!(status: :processing, data: nil)

        described_class.regenerate_ai_stats(row)

        expect(row.reload).to be_pending
      end
    end

    context "without stored stats" do
      it "gives a stuck processing row with other data back its completed state" do
        row.update!(status: :processing, data: { "short_summary" => "Alt" })

        described_class.regenerate_ai_stats(row)

        expect(row.reload).to be_completed
        expect(row.data).to eq("short_summary" => "Alt")
        expect(Mitmachbox::EvaluationAiFindings).not_to have_received(:new)
      end

      it "gives a stuck processing row without data back its pending state" do
        row.update!(status: :processing, data: nil)

        described_class.regenerate_ai_stats(row)

        expect(row.reload).to be_pending
      end

      it "leaves a completed row unchanged and asks nothing" do
        row.update!(status: :completed, data: { "short_summary" => "Alt" })

        described_class.regenerate_ai_stats(row)

        expect(row.reload).to be_completed
        expect(row.data).to eq("short_summary" => "Alt")
        expect(Mitmachbox::EvaluationAiSummary).not_to have_received(:new)
      end
    end
  end

  # The AI analysis of the free texts: texts -> themes -> tone, only in the
  # on-demand AI run, never in the hourly refresh. The texts are local to the
  # run and never stored.
  describe "open-answer themes" do
    let(:switch_key) { "feature.mitmachbox.ai_open_answers" }
    let(:text_questions) do
      [{ question_id: 11, prompt: "Was fehlt?", total: 12, texts: [{ local: 1, text: "Bänke", changed: false }] }]
    end
    let(:themes) do
      [{ "question_id" => 11, "prompt" => "Was fehlt?", "total" => 12, "analysed" => 12, "skipped" => nil,
         "themes" => [{ "title" => "Mehr Sitzplätze", "summary" => "Mehr Platz.", "count" => 5 }] }]
    end
    let(:previous_themes) { { "generated_at" => "2026-11-01T08:00:00Z", "tone" => "alt", "questions" => [] } }
    let(:texts_service) { instance_double(Mitmachbox::OpenAnswerTexts, call: text_questions) }
    let(:themes_service) { instance_double(Mitmachbox::OpenAnswerThemes, call: themes) }
    let(:tone_service) { instance_double(Mitmachbox::OpenAnswerTone, call: "kritisch konstruktiv") }

    def switch(value)
      phase.settings.find_by(key: switch_key).update!(value: value)
      phase.reload
    end

    before do
      allow(Mitmachbox::OpenAnswerTexts).to receive(:new).and_return(texts_service)
      allow(Mitmachbox::OpenAnswerThemes).to receive(:new).and_return(themes_service)
      allow(Mitmachbox::OpenAnswerTone).to receive(:new).and_return(tone_service)
      allow(Rails.logger).to receive(:warn)
      allow(Rails.logger).to receive(:error)
    end

    it "is one of the AI data keys" do
      expect(ProjektEvaluations::GeneratePhaseEvaluation::AI_DATA_KEYS).to include(:open_answer_themes)
    end

    context "with the switch on" do
      before { switch("active") }

      it "with the switch on, stores themes and tone next to findings and summary" do
        described_class.call(row)

        data = row.reload.data
        expect(data["open_answer_themes"]).to include("tone" => "kritisch konstruktiv", "questions" => themes)
        expect(data["open_answer_themes"]["generated_at"]).to be_present
        expect(data["key_findings"]).to eq(findings)
        expect(data["short_summary"]).to eq(summary)
        expect(Mitmachbox::OpenAnswerTexts).to have_received(:new).with(phase, hash_including(responses_total: 40))
        expect(Mitmachbox::OpenAnswerThemes).to have_received(:new).with(phase, text_questions)
        expect(Mitmachbox::OpenAnswerTone).to have_received(:new).with(phase, text_questions)
      end

      it "hands the fresh themes of this run to findings and summary" do
        described_class.call(row)

        [Mitmachbox::EvaluationAiFindings, Mitmachbox::EvaluationAiSummary].each do |service|
          expect(service).to have_received(:new).with(
            phase, hash_including(responses_total: 40),
            themes: hash_including(tone: "kritisch konstruktiv", questions: themes)
          )
        end
      end

      it "hands the kept previous themes to findings and summary after a platform error" do
        row.update!(data: { "open_answer_themes" => previous_themes })
        allow(texts_service).to receive(:call).and_raise(Mitmachbox::ApiError.new(api_message: "x"))

        described_class.call(row)

        [Mitmachbox::EvaluationAiFindings, Mitmachbox::EvaluationAiSummary].each do |service|
          expect(service).to have_received(:new).with(phase, hash_including(responses_total: 40), themes: previous_themes.deep_symbolize_keys)
        end
      end

      it "stores no text, only what the themes service returns" do
        described_class.call(row)

        expect(row.reload.data.to_json).not_to include("Bänke")
        expect(row.data["open_answer_themes"].keys).to match_array(%w[generated_at tone questions])
      end

      it "stores a nil tone when the tone call yields nothing" do
        allow(tone_service).to receive(:call).and_return(nil)

        described_class.call(row)

        expect(row.reload.data["open_answer_themes"]).to include("tone" => nil, "questions" => themes)
      end

      it "keeps the previous themes when the themes come back nil, and still stores findings and summary" do
        row.update!(data: { "open_answer_themes" => previous_themes })
        allow(themes_service).to receive(:call).and_return(nil)

        described_class.call(row)

        data = row.reload.data
        expect(data["open_answer_themes"]).to eq(previous_themes)
        expect(data["key_findings"]).to eq(findings)
        expect(Mitmachbox::OpenAnswerTone).not_to have_received(:new)
      end

      it "a platform error on page 3 keeps the previous themes, still stores findings and summary, logs only the class" do
        row.update!(data: { "open_answer_themes" => previous_themes })
        allow(texts_service).to receive(:call).and_raise(Mitmachbox::ApiError.new(api_message: "Max Mustermann 0821 123456"))

        described_class.call(row)

        data = row.reload.data
        expect(row).to be_completed
        expect(data["open_answer_themes"]).to eq(previous_themes)
        expect(data["key_findings"]).to eq(findings)
        expect(data["short_summary"]).to eq(summary)
        expect(data["stats"]["responses_total"]).to eq(40)
        expect(Rails.logger).to have_received(:warn).with(include("Mitmachbox::ApiError"))
        expect(Rails.logger).not_to have_received(:warn).with(include("Mustermann"))
        expect(Rails.logger).not_to have_received(:warn).with(include("0821"))
        expect(Mitmachbox::OpenAnswerThemes).not_to have_received(:new)
      end

      it "stores no themes when there were none and the platform fails" do
        allow(texts_service).to receive(:call).and_raise(Mitmachbox::ConnectionError.new("down"))

        described_class.call(row)

        expect(row.reload.data.keys).not_to include("open_answer_themes")
        expect(row.data["key_findings"]).to eq(findings)
      end

      it "removes stored themes when the phase has no open question any more" do
        row.update!(data: { "open_answer_themes" => previous_themes })
        allow(texts_service).to receive(:call).and_return([])

        described_class.call(row)

        expect(row.reload.data.keys).not_to include("open_answer_themes")
      end
    end

    context "with the switch off" do
      before do
        switch("")
        row.update!(data: { "open_answer_themes" => previous_themes })
      end

      it "with the switch off, makes no open-answers call and removes stored themes" do
        described_class.call(row)

        data = row.reload.data
        expect(data.keys).not_to include("open_answer_themes")
        expect(data["key_findings"]).to eq(findings)
        expect(Mitmachbox::OpenAnswerTexts).not_to have_received(:new)
        expect(Mitmachbox::OpenAnswerThemes).not_to have_received(:new)
        expect(Mitmachbox::OpenAnswerTone).not_to have_received(:new)
        expect(Mitmachbox::EvaluationAiFindings).to have_received(:new).with(phase, anything, themes: nil)
        expect(Mitmachbox::EvaluationAiSummary).to have_received(:new).with(phase, anything, themes: nil)
      end

      it "removes stored themes in a regenerate as well" do
        row.update!(status: :completed, data: { "stats" => stats.stringify_keys, "open_answer_themes" => previous_themes })

        described_class.regenerate_ai_stats(row)

        expect(row.reload.data.keys).not_to include("open_answer_themes")
        expect(row.data["key_findings"]).to eq(findings)
        expect(Mitmachbox::OpenAnswerTexts).not_to have_received(:new)
      end
    end

    context "without AI" do
      before do
        switch("active")
        allow(Ai::Settings).to receive(:ai_available?).and_return(false)
        row.update!(status: :completed, data: { "stats" => stats.stringify_keys, "open_answer_themes" => previous_themes })
      end

      it "without AI, keeps the stored themes and makes no call" do
        described_class.call(row)

        expect(row.reload.data["open_answer_themes"]).to eq(previous_themes)
        expect(Mitmachbox::OpenAnswerTexts).not_to have_received(:new)
        expect(Mitmachbox::OpenAnswerThemes).not_to have_received(:new)
        expect(Mitmachbox::OpenAnswerTone).not_to have_received(:new)
      end

      it "leaves the instance unchanged on a regenerate" do
        before_data = row.reload.data.deep_dup

        described_class.regenerate_ai_stats(row)

        expect(row.reload.data).to eq(before_data)
        expect(Mitmachbox::OpenAnswerTexts).not_to have_received(:new)
      end

      it "keeps the stored themes even with the switch off" do
        switch("")

        described_class.call(row)

        expect(row.reload.data["open_answer_themes"]).to eq(previous_themes)
      end
    end

    describe ".regenerate_ai_stats" do
      before do
        switch("active")
        row.update!(status: :completed, generated_at: 1.day.ago,
                    data: { "phase_type" => "ProjektPhase::MitmachboxPhase", "stats" => stats.stringify_keys,
                            "key_findings" => [{ "title" => "Alt" }] })
      end

      it "regenerate reads stored stats and reads only the texts live" do
        described_class.regenerate_ai_stats(row)

        data = row.reload.data
        expect(data["open_answer_themes"]).to include("tone" => "kritisch konstruktiv", "questions" => themes)
        expect(data["stats"]).to eq(stats.stringify_keys)
        expect(Mitmachbox::EvaluationStats).not_to have_received(:call)
        expect(Mitmachbox::OpenAnswerTexts).to have_received(:new).with(phase, hash_including(responses_total: 40))
      end

      it "hands the fresh themes to findings and summary" do
        described_class.regenerate_ai_stats(row)

        expect(Mitmachbox::EvaluationAiFindings).to have_received(:new)
          .with(phase, hash_including(responses_total: 40), themes: hash_including(questions: themes))
        expect(Mitmachbox::EvaluationAiSummary).to have_received(:new)
          .with(phase, hash_including(responses_total: 40), themes: hash_including(questions: themes))
      end

      it "keeps the previous themes on a platform error" do
        row.update!(data: row.data.merge("open_answer_themes" => previous_themes))
        allow(texts_service).to receive(:call).and_raise(Mitmachbox::ConnectionError.new("down"))

        described_class.regenerate_ai_stats(row)

        expect(row.reload.data["open_answer_themes"]).to eq(previous_themes)
        expect(row.data["key_findings"]).to eq(findings)
      end
    end

    describe ".refresh_regular_stats" do
      it "the hourly regular refresh makes no open-answers call and keeps the stored themes" do
        switch("active")
        row.update!(status: :completed,
                    data: { "stats" => { "responses_total" => 1 }, "open_answer_themes" => previous_themes })

        described_class.refresh_regular_stats(row)

        expect(row.reload.data["open_answer_themes"]).to eq(previous_themes)
        expect(row.data["stats"]["responses_total"]).to eq(40)
        expect(Mitmachbox::OpenAnswerTexts).not_to have_received(:new)
        expect(Mitmachbox::OpenAnswerThemes).not_to have_received(:new)
        expect(Mitmachbox::OpenAnswerTone).not_to have_received(:new)
      end
    end
  end

  describe ".refresh_regular_stats" do
    it "replaces the stats and keeps the rest" do
      row.update!(status: :completed, data: { "short_summary" => "Alt", "stats" => { "responses_total" => 1 } })

      described_class.refresh_regular_stats(row)

      row.reload
      expect(row.data["stats"]["responses_total"]).to eq(40)
      expect(row.data["short_summary"]).to eq("Alt")
    end

    it "logs a platform error by its class only" do
      row.update!(status: :completed, data: { "stats" => { "responses_total" => 1 } })
      allow(Mitmachbox::EvaluationStats).to receive(:call)
        .and_raise(Mitmachbox::ApiError.new(api_message: "Max Mustermann"))
      allow(Rails.logger).to receive(:error)

      described_class.refresh_regular_stats(row)

      expect(Rails.logger).to have_received(:error).with(include("Mitmachbox::ApiError")).once
      expect(Rails.logger).not_to have_received(:error).with(include("Max Mustermann"))
    end

    it "keeps the old data when the platform fails" do
      row.update!(status: :completed, data: { "stats" => { "responses_total" => 1 } })
      allow(Mitmachbox::EvaluationStats).to receive(:call).and_raise(Mitmachbox::ConnectionError.new("down"))

      expect(described_class.refresh_regular_stats(row)).to be_nil
      expect(row.reload.data["stats"]["responses_total"]).to eq(1)
      expect(row).to be_completed
    end
  end

  describe "the project AI summary" do
    let!(:proposal_phase) { create(:proposal_phase, projekt: projekt, active: true) }

    before do
      allow(ProjektEvaluations::GenerateAiProjectSummary).to receive(:call).and_return("Zusammenfassung")
      allow(ProjektEvaluations::GenerateProjectContentSummary).to receive(:call).and_return("Inhalt")
    end

    it "passes the Mitmachbox totals into the project summary" do
      ProjektEvaluations::GenerateEvaluation.call(projekt)

      expect(ProjektEvaluations::GenerateAiProjectSummary).to have_received(:call) do |_projekt, summary_stats|
        mitmachbox_entry = summary_stats[:phases].find { |entry| entry[:phase_type] == "ProjektPhase::MitmachboxPhase" }

        expect(summary_stats[:phases].size).to eq(2)
        expect(mitmachbox_entry[:stats][:responses_total]).to eq(40)
        expect(summary_stats[:totals]).to eq(
          total_participants: 40, total_contributions: 7, total_supports: 0, phases_count: 2
        )
      end
    end

    context "when the platform fails during the project evaluation" do
      let(:stored_stats) { stats.stringify_keys }

      before do
        evaluation.projekt_phase_evaluations.create!(
          projekt_phase: phase, status: :completed, generated_at: 2.hours.ago,
          data: { "phase_type" => "ProjektPhase::MitmachboxPhase", "stats" => stored_stats }
        )
        allow(Mitmachbox::EvaluationStats).to receive(:call).and_raise(Mitmachbox::ConnectionError.new("down"))
      end

      it "completes and takes the Mitmachbox totals from the stored row" do
        result = ProjektEvaluations::GenerateEvaluation.call(projekt)

        expect(result).to be_completed
        expect(result.data["totals"]).to include("total_participants" => 40, "total_contributions" => 7,
                                                  "phases_count" => 2)
        expect(phase.reload.projekt_phase_evaluation).to be_failed
        expect(phase.projekt_phase_evaluation.data["stats"]["responses_total"]).to eq(40)
      end

      it "calls the platform only for the phase rows, not for the project totals" do
        ProjektEvaluations::GenerateEvaluation.call(projekt)

        expect(Mitmachbox::EvaluationStats).to have_received(:call).once
      end

      it "counts a phase without a stored row as empty" do
        phase.projekt_phase_evaluation.destroy

        totals = ProjektEvaluations::AggregateStatistics.call(projekt.reload)[:totals]

        expect(totals[:total_participants]).to eq(0)
        expect(Mitmachbox::EvaluationStats).not_to have_received(:call)
      end

      it "keeps the live read raising for a single phase" do
        expect { ProjektEvaluations::AggregateStatistics.new(projekt).call_for_phase(phase) }
          .to raise_error(Mitmachbox::ConnectionError)
      end
    end

    describe "logging" do
      let(:platform_error) { Mitmachbox::ApiError.new(api_message: "Max Mustermann") }

      before do
        allow(Rails.logger).to receive(:error)
        allow(Rails.logger).to receive(:warn)
      end

      it "logs a platform error of the whole generation by its class only" do
        allow(ProjektEvaluations::AggregateStatistics).to receive(:call).and_raise(platform_error)

        expect { ProjektEvaluations::GenerateEvaluation.call(projekt) }.to raise_error(Mitmachbox::ApiError)

        expect(Rails.logger).to have_received(:error).with(include("Mitmachbox::ApiError"))
        expect(Rails.logger).not_to have_received(:error).with(include("Max Mustermann"))
      end

      it "logs a platform error of a generated part by its class only" do
        allow(ProjektEvaluations::GenerateAiProjectSummary).to receive(:call).and_raise(platform_error)

        ProjektEvaluations::GenerateEvaluation.call(projekt)

        expect(Rails.logger).to have_received(:warn).with(include("Mitmachbox::ApiError"))
        expect(Rails.logger).not_to have_received(:warn).with(include("Max Mustermann"))
      end

      it "logs a platform error of a phase row by its class only" do
        allow(ProjektEvaluations::GeneratePhaseEvaluation).to receive(:call).and_raise(platform_error)

        ProjektEvaluations::GenerateEvaluation.call(projekt)

        expect(Rails.logger).to have_received(:warn).with(include("Mitmachbox::ApiError")).at_least(:once)
        expect(Rails.logger).not_to have_received(:warn).with(include("Max Mustermann"))
      end
    end

    it "still stores the Mitmachbox phase and its totals in the evaluation" do
      evaluation = ProjektEvaluations::GenerateEvaluation.call(projekt)

      mitmachbox_row = evaluation.projekt_phase_evaluations.find_by(projekt_phase: phase)
      expect(mitmachbox_row).to be_completed
      expect(mitmachbox_row.data["stats"]["responses_total"]).to eq(40)
      expect(evaluation.data["totals"]["total_participants"]).to eq(40)
    end
  end
end

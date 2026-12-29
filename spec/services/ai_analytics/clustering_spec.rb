require "rails_helper"

# What the two groupings (topics, sentiment) send to the model and what they
# accept back: whole contributions out, only real contributions in.
describe "AI grouping of contributions" do
  let(:phase) { create(:proposal_phase) }
  let(:chat) { instance_double(RubyLLM::Chat) }
  let(:prompts) { [] }
  let(:answer) { { "topics" => [] } }
  let(:unassigned_name) { I18n.t("custom.ai_stats.topic_clustering.unassigned") }

  before do
    allow(chat).to receive(:with_instructions).and_return(chat)
    allow(chat).to receive(:ask) do |prompt|
      prompts << prompt
      RubyLLM::Message.new(role: :assistant, content: answer.is_a?(String) ? answer : answer.to_json)
    end
    allow(Ai::RubyLlmFactory).to receive(:chat_with_json_output).and_return(chat)
    response = double(parsed_response: { "consul_ai_prompt" => { "prompt" => "Group them." } })
    allow(DtApi::Client).to receive(:new).and_return(double(consul_ai_prompts: double(get: response)))
  end

  def topic(name, *ids)
    { "name" => name, "subtopics" => [{ "name" => "#{name} im Detail", "resource_ids" => ids }] }
  end

  def ids_by_topic(topics)
    topics.to_h { |item| [item["name"], item["subtopics"].flat_map { it["resource_ids"] }] }
  end

  [AiAnalytics::TopicClustering, AiAnalytics::SemanticClustering].each do |service|
    describe service do
      let!(:first) { create(:proposal, projekt_phase: phase) }
      let!(:second) { create(:proposal, projekt_phase: phase) }

      context "with a request far behind the first 300 characters" do
        let(:answer) { { "topics" => [topic("Verkehr", first.id, second.id)] } }

        it "sends the whole contribution, without its markup" do
          text = "<p>#{"Einleitung ohne Anliegen. " * 45}</p><p>Bitte einen Zebrastreifen.</p>"
          first.update!(description: text)

          service.call(phase)

          expect(text.index("Zebrastreifen")).to be > 1000
          expect(prompts.first).to include("Bitte einen Zebrastreifen.")
          expect(prompts.first).not_to include("<p>")
        end
      end

      context "with an invented id" do
        let(:answer) { { "topics" => [topic("Verkehr", first.id, 999_999_999), topic("Grün", second.id)] } }

        it "drops the id" do
          expect(ids_by_topic(service.call(phase))).to eq("Verkehr" => [first.id], "Grün" => [second.id])
        end
      end

      context "with a contribution in two topics" do
        let(:answer) { { "topics" => [topic("Verkehr", first.id, second.id), topic("Grün", second.id)] } }

        it "counts it once and drops the topic left empty" do
          expect(ids_by_topic(service.call(phase))).to eq("Verkehr" => [first.id, second.id])
        end
      end

      context "with a contribution left out" do
        let(:answer) { { "topics" => [topic("Verkehr", first.id)] } }

        it "lists it as not assigned, at the end" do
          topics = service.call(phase)

          expect(ids_by_topic(topics)).to eq("Verkehr" => [first.id], unassigned_name => [second.id])
          expect(topics.last["unassigned"]).to be true
        end
      end

      ["no JSON, but the word topics", { "topics" => [] }, { "topics" => nil }].each do |unusable|
        context "with the unusable answer #{unusable.inspect}" do
          let(:answer) { unusable }

          it "reports a failure instead of an empty result" do
            expect(service.call(phase)).to be_nil
          end
        end
      end

      it "reports a failure when the call fails" do
        allow(chat).to receive(:ask).and_raise(StandardError, "boom")

        expect(service.call(phase)).to be_nil
      end

      it "returns an empty result for a phase without contributions" do
        expect(service.call(create(:proposal_phase))).to eq([])
      end
    end
  end
end

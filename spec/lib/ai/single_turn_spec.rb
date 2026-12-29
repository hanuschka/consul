require "rails_helper"

describe Ai::SingleTurn do
  describe ".json" do
    let(:schema) { { type: "object" } }
    let(:args) { { schema: schema, instructions: "Do it.", input: "Input", feature: "mitmachbox.translate" } }

    context "over the Responses API" do
      let(:profile) { instance_double(Ai::ModelProfile, responses?: true, model: "gpt-test") }

      before do
        allow(Ai::ModelProfile).to receive(:default).and_return(profile)
        allow(OpenaiApi::Responses).to receive(:json).and_return({ "items" => [] })
      end

      it "passes the time limit through" do
        described_class.json(**args, timeout_seconds: 45)

        expect(OpenaiApi::Responses).to have_received(:json).with(
          schema: schema, instructions: "Do it.", input: "Input", model: "gpt-test",
          feature: "mitmachbox.translate", timeout_seconds: 45
        )
      end

      it "sends no time limit when none is given" do
        described_class.json(**args)

        expect(OpenaiApi::Responses).to have_received(:json).with(hash_including(timeout_seconds: nil))
      end
    end

    context "over ruby_llm" do
      let(:profile) { instance_double(Ai::ModelProfile, responses?: false, model: "claude-test") }
      let(:chat) { double("chat") }

      before do
        allow(Ai::ModelProfile).to receive(:default).and_return(profile)
        allow(chat).to receive_messages(with_schema: chat, with_instructions: chat, ask: :response)
        allow(Ai::RubyLlmFactory).to receive(:chat_for).and_return(chat)
        allow(Ai::RubyLlmFactory).to receive(:cache_prefix).and_return(chat)
        allow(Ai::StructuredOutput).to receive(:content_of).with(:response).and_return({ "items" => [] })
      end

      it "passes the time limit to the chat as its request timeout" do
        expect(described_class.json(**args, timeout_seconds: 45)).to eq("items" => [])

        expect(Ai::RubyLlmFactory).to have_received(:chat_for)
          .with(profile, feature: "mitmachbox.translate", request_timeout: 45)
      end

      it "leaves the request timeout to the configuration when none is given" do
        described_class.json(**args)

        expect(Ai::RubyLlmFactory).to have_received(:chat_for)
          .with(profile, feature: "mitmachbox.translate", request_timeout: nil)
      end
    end
  end
end

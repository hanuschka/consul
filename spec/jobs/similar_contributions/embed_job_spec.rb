require "rails_helper"

describe SimilarContributions::EmbedJob do
  let(:proposal) { create(:proposal) }

  it "delegates to the embed service with the resource" do
    allow(SimilarContributions::Embed).to receive(:call)

    described_class.perform_now(proposal)

    expect(SimilarContributions::Embed).to have_received(:call).with(proposal)
  end

  it "does not rescue errors raised by the service" do
    allow(SimilarContributions::Embed).to receive(:call).and_raise(StandardError, "boom")

    expect { described_class.perform_now(proposal) }.to raise_error(StandardError, "boom")
  end

  context "when the vector store or the embedding provider is not available" do
    before do
      allow(SimilarContributions::Embed).to receive(:available?).and_return(false)
      allow(Ai::RubyLlmFactory).to receive(:embed)
    end

    it "embeds nothing and does not call the provider" do
      expect { described_class.perform_now(proposal) }.not_to raise_error

      expect(Ai::RubyLlmFactory).not_to have_received(:embed)
    end

    it "makes the embed service answer zero" do
      expect(SimilarContributions::Embed.call(proposal)).to eq 0
    end
  end
end

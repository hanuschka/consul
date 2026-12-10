require "rails_helper"

describe Mitmachbox::Resources::Versions do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:versions) { described_class.new(client) }

  it "patches the languages of a version" do
    allow(client).to receive(:patch).and_return({ "languages" => ["en"] })

    result = versions.update_languages(3, 5, %w[en tr])

    expect(client).to have_received(:patch).with("/surveys/3/versions/5", body: { languages: %w[en tr] })
    expect(result).to eq({ "languages" => ["en"] })
  end

  it "sends an empty language list" do
    allow(client).to receive(:patch)

    versions.update_languages(3, 5, [])

    expect(client).to have_received(:patch).with("/surveys/3/versions/5", body: { languages: [] })
  end

  it "marks the Leichte Sprache texts as reviewed" do
    allow(client).to receive(:post).and_return({ "ok" => true })

    expect(versions.review_easy_language(3, 5)).to eq({ "ok" => true })
    expect(client).to have_received(:post).with("/surveys/3/versions/5/easy-language-review", body: {})
  end

  it "withdraws the Leichte Sprache review" do
    allow(client).to receive(:delete).and_return({ "ok" => true })

    expect(versions.withdraw_easy_language_review(3, 5)).to eq({ "ok" => true })
    expect(client).to have_received(:delete).with("/surveys/3/versions/5/easy-language-review")
  end

  it "percent-encodes the ids of the language calls" do
    allow(client).to receive(:delete)

    versions.withdraw_easy_language_review("a/b", "c?d")

    expect(client).to have_received(:delete).with("/surveys/a%2Fb/versions/c%3Fd/easy-language-review")
  end
end

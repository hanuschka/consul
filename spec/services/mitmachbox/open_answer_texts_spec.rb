require "rails_helper"

# The visible free texts of a phase's open questions, read live from the
# platform and scrubbed. Invented texts only.
describe Mitmachbox::OpenAnswerTexts do
  let(:phase) { create(:mitmachbox_phase) }
  let(:survey_id) { phase.mitmachbox_survey_id }
  let(:resource) { instance_double(Mitmachbox::Resources::OpenAnswers) }
  let(:client) { instance_double(Mitmachbox::Client, open_answers: resource) }
  let(:stats) do
    { "linked" => true, "published" => true,
      "results" => {
        "questions" => [
          { "id" => 11, "prompt" => "Was fehlt?", "open_answer_count" => 3 },
          { "id" => 12, "prompt" => "Wie gefällt es?", "open_answer_count" => 0 },
          { "id" => 13, "prompt" => "Ohne Zahl" }
        ]
      } }
  end

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
  end

  def page(texts, total: texts.size)
    { "items" => texts.map.with_index { |text, i| { "id" => 1000 + i, "text" => text, "source" => "device", "location" => "Rathaus" } },
      "total" => total, "page" => 1 }
  end

  def call(stats_hash = stats)
    described_class.new(phase, stats_hash).call
  end

  it "fetches the visible texts of each open question without include_hidden" do
    allow(resource).to receive(:list).and_return(page(%w[Bänke Licht Wasser]))

    call

    expect(resource).to have_received(:list).once.with(survey_id, question_id: 11, page: 1)
  end

  it "reads the stats with symbol keys as well" do
    allow(resource).to receive(:list).and_return(page(%w[Bänke]))

    result = call(stats.deep_symbolize_keys)

    expect(result.pluck(:question_id)).to eq([11])
  end

  it "stops at 300 texts per question" do
    allow(resource).to receive(:list) do |_id, question_id:, page:|
      { "items" => Array.new(50) { |i| { "id" => page * 100 + i, "text" => "Text #{page}-#{i}" } }, "total" => 1000, "page" => page }
    end

    result = call

    expect(result.first[:texts].size).to eq(300)
    expect(result.first[:total]).to eq(1000)
    expect(resource).to have_received(:list).exactly(6).times
  end

  it "stops at the last page" do
    allow(resource).to receive(:list) do |_id, question_id:, page:|
      page == 1 ? page(Array.new(50) { |i| "Text #{i}" }, total: 60) : page(Array.new(10) { |i| "Rest #{i}" }, total: 60)
    end

    result = call

    expect(result.first[:texts].size).to eq(60)
    expect(resource).to have_received(:list).twice
  end

  it "stops at an empty page" do
    allow(resource).to receive(:list) do |_id, question_id:, page:|
      page == 1 ? page(Array.new(50) { |i| "Text #{i}" }, total: 500) : page([], total: 500)
    end

    result = call

    expect(result.first[:texts].size).to eq(50)
    expect(resource).to have_received(:list).twice
  end

  it "keeps paging when the platform sends no total, until a short page" do
    allow(resource).to receive(:list) do |_id, question_id:, page:|
      items = Array.new(page == 1 ? 50 : 20) { |i| { "id" => page * 100 + i, "text" => "Text #{page}-#{i}" } }
      { "items" => items, "page" => page }
    end

    result = call

    expect(result.first[:texts].size).to eq(70)
    expect(result.first[:total]).to eq(70)
    expect(resource).to have_received(:list).twice
  end

  it "skips questions without open answers" do
    allow(resource).to receive(:list).and_return(page(%w[Bänke]))

    call

    expect(resource).to have_received(:list).once
    expect(resource).not_to have_received(:list).with(survey_id, question_id: 12, page: anything)
    expect(resource).not_to have_received(:list).with(survey_id, question_id: 13, page: anything)
  end

  it "returns scrubbed texts and marks the changed ones" do
    allow(resource).to receive(:list).and_return(page(["Mehr Bänke bitte", "Ruf mich an: 0821 123456"], total: 2))

    texts = call.first[:texts]

    expect(texts.first).to eq(local: 1, text: "Mehr Bänke bitte", changed: false)
    expect(texts.second).to eq(local: 2, text: "Ruf mich an: [entfernt]", changed: true)
  end

  it "numbers the texts run-locally from 1, never by the platform id" do
    allow(resource).to receive(:list).and_return(page(%w[a b c]))

    texts = call.first[:texts]

    expect(texts.pluck(:local)).to eq([1, 2, 3])
    expect(texts.flat_map(&:keys).uniq).to contain_exactly(:local, :text, :changed)
  end

  it "returns one entry per question with its prompt and the platform's total" do
    allow(resource).to receive(:list).and_return(page(%w[Bänke Licht], total: 7))

    expect(call).to match([include(question_id: 11, prompt: "Was fehlt?", total: 7)])
  end

  it "returns nothing without a platform call when the platform is not configured" do
    allow(Mitmachbox).to receive(:configured?).and_return(false)

    expect(call).to eq([])
    expect(Mitmachbox::Client).not_to have_received(:new)
  end

  it "lets a platform error through" do
    allow(resource).to receive(:list).and_raise(Mitmachbox::Error, "boom")

    expect { call }.to raise_error(Mitmachbox::Error)
  end

  it "raises and returns nothing partial when the platform fails on page 3" do
    allow(resource).to receive(:list) do |_id, question_id:, page:|
      raise Mitmachbox::ApiError, "boom" if page == 3

      { "items" => Array.new(50) { |i| { "id" => page * 100 + i, "text" => "Text #{page}-#{i}" } }, "total" => 400, "page" => page }
    end

    result = nil

    expect { result = call }.to raise_error(Mitmachbox::ApiError)
    expect(result).to be_nil
    expect(resource).to have_received(:list).exactly(3).times
  end
end

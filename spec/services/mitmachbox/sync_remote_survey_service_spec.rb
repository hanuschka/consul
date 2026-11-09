require "rails_helper"

describe Mitmachbox::SyncRemoteSurveyService do
  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys) }
  let(:client) { instance_double(Mitmachbox::Client, surveys: surveys) }
  let(:user) { create(:administrator).user }
  let(:projekt) { create(:projekt, name: "Bibliothek") }
  let(:phase) do
    create(:mitmachbox_phase, projekt: projekt, phase_tab_name: "Umfrage", mitmachbox_survey_id: 55,
           start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 31))
  end

  before do
    set_setting("url", "https://beteiligung.example.de")
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).with(acting_user: user).and_return(client)
  end

  def call(**options)
    described_class.call(projekt_phase: phase, acting_user: user, **options)
  end

  it "updates the survey once with the derived attributes and returns the survey" do
    expected = Mitmachbox::SurveyAttributes.new(phase).to_h
    expect(surveys).to receive(:update).with("55", expected).once.and_return("id" => 55)

    result = call

    expect(result).to be_success
    expect(result.data).to eq("id" => 55)
    expect(expected).to include(starts_on: "2026-12-01", ends_on: "2026-12-31")
  end

  it "sends only title and project with include_schedule: false" do
    expected = Mitmachbox::SurveyAttributes.new(phase).to_h(include_schedule: false)
    expect(surveys).to receive(:update).with("55", expected).once.and_return("id" => 55)

    expect(call(include_schedule: false)).to be_success
    expect(expected.keys).to eq %i[title project]
  end

  describe "a survey whose platform project belongs elsewhere (foreign_project)" do
    let(:foreign) { Mitmachbox::ForbiddenError.new(api_code: "foreign_project", api_message: "foreign") }
    let(:attributes) { Mitmachbox::SurveyAttributes.new(phase).to_h }

    it "retries once without the project and succeeds with note :foreign_project" do
      expect(surveys).to receive(:update).with("55", attributes).ordered.and_raise(foreign)
      expect(surveys).to receive(:update).with("55", attributes.except(:project)).ordered.and_return("id" => 55)

      result = call

      expect(result).to be_success
      expect(result.note).to eq :foreign_project
      expect(result.data).to eq("id" => 55)
    end

    it "fails with the retry's error when the retry fails too" do
      down = Mitmachbox::ConnectionError.new("down")
      allow(surveys).to receive(:update).with("55", attributes).and_raise(foreign)
      allow(surveys).to receive(:update).with("55", attributes.except(:project)).and_raise(down)

      result = call

      expect(result).not_to be_success
      expect(result.error).to be(down)
    end

    it "does not retry another forbidden error" do
      other = Mitmachbox::ForbiddenError.new(api_code: "forbidden")
      expect(surveys).to receive(:update).once.and_raise(other)

      expect(call.error).to be(other)
    end
  end

  it "has no note on a plain success" do
    allow(surveys).to receive(:update).and_return("id" => 55)

    expect(call.note).to be_nil
  end

  it "returns a failure carrying the error instead of raising" do
    error = Mitmachbox::ConnectionError.new("down")
    allow(surveys).to receive(:update).and_raise(error)

    result = call

    expect(result).not_to be_success
    expect(result.error).to be(error)
  end

  it "returns a failure for API errors such as a rejected project" do
    error = Mitmachbox::ValidationError.new(api_code: "invalid_project", api_message: "rejected")
    allow(surveys).to receive(:update).and_raise(error)

    expect(call.error).to be(error)
  end

  it "is a successful no-op when Mitmachbox is not configured" do
    allow(Mitmachbox).to receive(:configured?).and_return(false)
    expect(Mitmachbox::Client).not_to receive(:new)

    expect(call).to be_success
  end

  it "is a successful no-op when the phase has no remote survey yet" do
    phase.update_columns(mitmachbox_survey_id: nil)
    expect(Mitmachbox::Client).not_to receive(:new)

    expect(call).to be_success
  end
end

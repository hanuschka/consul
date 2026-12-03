require "rails_helper"

describe Mitmachbox::CreateRemoteSurveyService do
  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys) }
  let(:client) { instance_double(Mitmachbox::Client, surveys: surveys) }
  let(:user) { create(:administrator).user }
  let(:projekt) { create(:projekt, name: "Bibliothek") }
  let(:phase) do
    create(:mitmachbox_phase, projekt: projekt, phase_tab_name: "Umfrage", mitmachbox_survey_id: nil,
           start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 31))
  end

  before do
    set_setting("url", "https://beteiligung.example.de")
    allow(Mitmachbox::Client).to receive(:new).with(acting_user: user).and_return(client)
  end

  it "creates the survey with project and run dates and stores the returned id" do
    expected = Mitmachbox::SurveyAttributes.new(phase).to_h
    expect(surveys).to receive(:create).with(**expected).and_return("id" => 55)

    described_class.new(projekt_phase: phase, acting_user: user).call

    expect(phase.reload.mitmachbox_survey_id).to eq "55"
    expect(expected).to include(title: "Bibliothek – Umfrage (##{phase.id})", starts_on: "2026-12-01",
                                ends_on: "2026-12-31")
    expect(expected[:project]).to include(external_id: projekt.id.to_s)
  end

  context "when the platform does not answer in time" do
    let(:title) { Mitmachbox::SurveyAttributes.new(phase).title }

    before do
      # error.rb defines the whole error family; Zeitwerk only knows it by Mitmachbox::Error.
      Mitmachbox::Error
      allow(surveys).to receive(:create).and_raise(Mitmachbox::ConnectionError.new)
    end

    def call
      described_class.new(projekt_phase: phase, acting_user: user).call
    end

    it "binds the survey the platform created anyway, found by its title" do
      allow(surveys).to receive(:latest_drafts).and_return("data" => [{ "id" => 55, "title" => title }])

      expect(call).to include("id" => 55)

      expect(phase.reload.mitmachbox_survey_id).to eq "55"
    end

    it "raises the timeout when there is no such draft" do
      allow(surveys).to receive(:latest_drafts).and_return("data" => [])

      expect { call }.to raise_error(Mitmachbox::ConnectionError)

      expect(phase.reload.mitmachbox_survey_id).to be_blank
    end
  end
end

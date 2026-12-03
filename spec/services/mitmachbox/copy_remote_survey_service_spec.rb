require "rails_helper"

describe Mitmachbox::CopyRemoteSurveyService do
  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys) }
  let(:client) { instance_double(Mitmachbox::Client, surveys: surveys) }
  let(:user) { create(:administrator).user }
  let(:source_projekt) { create(:projekt, name: "Bibliothek") }
  let(:copy_projekt) { create(:projekt, name: "Bibliothek (Kopie)") }
  let(:source_phase) { create(:mitmachbox_phase, projekt: source_projekt, mitmachbox_survey_id: 7) }
  let(:copy_phase) do
    create(:mitmachbox_phase, projekt: copy_projekt, phase_tab_name: "Umfrage", mitmachbox_survey_id: nil)
  end

  before do
    # error.rb defines the whole error family; Zeitwerk only knows it by Mitmachbox::Error.
    Mitmachbox::Error
    set_setting("url", "https://beteiligung.example.de")
    allow(Mitmachbox::Client).to receive(:new).with(acting_user: user).and_return(client)
  end

  def call
    described_class.call(source_phase: source_phase, copy_phase: copy_phase, acting_user: user)
  end

  it "copies the source survey for the copied phase's project and stores the returned id" do
    attributes = Mitmachbox::SurveyAttributes.new(copy_phase)
    expect(surveys).to receive(:copy)
      .with("7", project: attributes.project, title: attributes.title)
      .and_return("id" => 56)
    allow(surveys).to receive(:update)

    expect(call).to eq("id" => 56)

    expect(copy_phase.reload.mitmachbox_survey_id).to eq "56"
    expect(attributes.project).to include(external_id: copy_projekt.id.to_s)
    expect(attributes.title).to eq "Bibliothek (Kopie) – Umfrage (##{copy_phase.id})"
  end

  it "gives the copy the copied phase's run dates, as a newly created survey gets them" do
    copy_phase.update!(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 31))
    allow(surveys).to receive(:copy).and_return("id" => 56)
    expect(surveys).to receive(:update).with("56", { starts_on: "2026-12-01", ends_on: "2026-12-31" })

    call
  end

  it "keeps the copy when setting the run dates fails, and logs it" do
    allow(surveys).to receive(:copy).and_return("id" => 56)
    allow(surveys).to receive(:update).and_raise(Mitmachbox::ApiError.new(http_status: 500))
    allow(Rails.logger).to receive(:warn)

    expect(call).to eq("id" => 56)

    expect(copy_phase.reload.mitmachbox_survey_id).to eq "56"
    expect(Rails.logger).to have_received(:warn).with(/run dates/)
  end

  context "when the platform does not answer in time" do
    let(:title) { Mitmachbox::SurveyAttributes.new(copy_phase).title }

    before do
      allow(surveys).to receive(:copy).and_raise(Mitmachbox::ConnectionError.new)
      allow(surveys).to receive(:update)
    end

    def drafts(*surveys)
      { "data" => surveys, "meta" => {} }
    end

    it "binds the copy the platform made anyway, found by its title, and gives it the run dates" do
      allow(surveys).to receive(:latest_drafts)
        .and_return(drafts({ "id" => 57, "title" => "Andere" }, { "id" => 56, "title" => title }))

      expect(call).to include("id" => 56)

      expect(copy_phase.reload.mitmachbox_survey_id).to eq "56"
      expect(surveys).to have_received(:update).with("56", anything)
    end

    it "raises the timeout when there is no such draft" do
      allow(surveys).to receive(:latest_drafts).and_return(drafts({ "id" => 57, "title" => "Andere" }))

      expect { call }.to raise_error(Mitmachbox::ConnectionError)

      expect(copy_phase.reload.mitmachbox_survey_id).to be_blank
    end

    it "does not take a draft another phase already carries" do
      create(:mitmachbox_phase, mitmachbox_survey_id: 56)
      allow(surveys).to receive(:latest_drafts).and_return(drafts({ "id" => 56, "title" => title }))

      expect { call }.to raise_error(Mitmachbox::ConnectionError)
    end

    it "raises the timeout when the drafts cannot be read either" do
      allow(surveys).to receive(:latest_drafts).and_raise(Mitmachbox::ApiError.new(http_status: 500))

      expect { call }.to raise_error(Mitmachbox::ConnectionError)
    end
  end

  it "leaves the copied phase untouched when the platform refuses" do
    allow(surveys).to receive(:copy).and_raise(Mitmachbox::ForbiddenError.new(http_status: 403, api_code: "foreign_project"))

    expect { call }.to raise_error(Mitmachbox::Error)

    expect(copy_phase.reload.mitmachbox_survey_id).to be_blank
  end
end

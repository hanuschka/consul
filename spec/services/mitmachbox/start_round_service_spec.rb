require "rails_helper"

describe Mitmachbox::StartRoundService do
  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys) }
  let(:client) { instance_double(Mitmachbox::Client, surveys: surveys) }
  let(:user) { create(:administrator).user }
  let(:projekt) { create(:projekt, name: "Bibliothek") }
  let(:title) { "Mitmachbox" }
  let(:round_number) { nil }
  let(:source_phase) do
    create(:mitmachbox_phase, projekt: projekt, phase_tab_name: title, mitmachbox_survey_id: 7)
  end

  before do
    # error.rb defines the whole error family; Zeitwerk only knows it by Mitmachbox::Error.
    Mitmachbox::Error
    set_setting("url", "https://beteiligung.example.de")
    allow(Mitmachbox::Client).to receive(:new).with(acting_user: user).and_return(client)
    allow(surveys).to receive(:find).with("7").and_return("id" => 7, "round_number" => round_number)
  end

  def call
    I18n.with_locale(:de) { described_class.call(source_phase: source_phase, acting_user: user) }
  end

  def name_of(phase)
    I18n.with_locale(:de) { phase.reload.phase_tab_name }
  end

  def setting(phase, key)
    phase.settings.find_by(key: key)&.value
  end

  it "creates an active Mitmachbox phase in the same projekt named after the source plus the round number" do
    allow(surveys).to receive(:start_round).and_return("id" => 61, "round_number" => 2)

    phase = call

    expect(phase).to be_persisted
    expect(phase).to be_a(ProjektPhase::MitmachboxPhase)
    expect(phase.projekt).to eq projekt
    expect(phase.active).to be true
    expect(phase.start_date).to be_nil
    expect(phase.end_date).to be_nil
    expect(phase.given_order).to be_nil
    expect(name_of(phase)).to eq "Mitmachbox – Runde 2"
  end

  context "when the source is itself round 2" do
    let(:title) { "Spielplatz – Runde 2" }
    let(:round_number) { 2 }

    it "strips the old suffix and counts on" do
      allow(surveys).to receive(:start_round).and_return("id" => 62, "round_number" => 3)

      expect(name_of(call)).to eq "Spielplatz – Runde 3"
    end
  end

  it "asks the platform for the round with the new phase's survey title and stores the returned id as a string" do
    sent_title = nil
    expect(surveys).to receive(:start_round) do |source_id, title:|
      sent_title = title
      expect(source_id).to eq "7"
      { "id" => 61, "round_number" => 2 }
    end

    phase = call

    expect(sent_title).to eq Mitmachbox::SurveyAttributes.new(phase).title
    expect(phase.reload.mitmachbox_survey_id).to eq "61"
  end

  it "copies the online answering and confirmation level settings of the source" do
    source_phase.settings.find_by!(key: "feature.general.answer_survey_online").update!(value: "active")
    source_phase.settings.find_by!(key: "feature.mitmachbox.confirmation_level").update!(value: "verified")
    allow(surveys).to receive(:start_round).and_return("id" => 61, "round_number" => 2)

    phase = call

    expect(setting(phase, "feature.general.answer_survey_online")).to eq "active"
    expect(setting(phase, "feature.mitmachbox.confirmation_level")).to eq "verified"
  end

  it "reports the round number of the platform's new round" do
    allow(surveys).to receive(:start_round).and_return("id" => 61, "round_number" => 2)
    service = described_class.new(source_phase: source_phase, acting_user: user)

    service.call

    expect(service.round_number).to eq 2
  end

  it "leaves no phase behind and re-raises when the platform refuses with a conflict" do
    source_phase
    allow(surveys).to receive(:start_round)
      .and_raise(Mitmachbox::ConflictError.new(http_status: 409, api_code: "round_exists"))

    expect { call }.to raise_error(Mitmachbox::ConflictError)
    expect(ProjektPhase.unscoped.count).to eq 1
  end

  it "leaves no phase behind when the platform cannot be reached" do
    source_phase
    allow(surveys).to receive(:start_round).and_raise(Mitmachbox::ConnectionError.new)

    expect { call }.to raise_error(Mitmachbox::ConnectionError)
    expect(ProjektPhase.unscoped.count).to eq 1
  end

  it "creates nothing when the source survey cannot be read" do
    source_phase
    allow(surveys).to receive(:find).and_raise(Mitmachbox::NotFoundError.new(http_status: 404))

    expect { call }.to raise_error(Mitmachbox::NotFoundError)
    expect(ProjektPhase.unscoped.count).to eq 1
  end

  describe "a 2xx answer without an id" do
    [{ "round_number" => 2 }, { "id" => "", "round_number" => 2 }, { "id" => nil }].each do |answer|
      it "raises Mitmachbox::Error and leaves no phase behind for #{answer.inspect}" do
        source_phase
        allow(surveys).to receive(:start_round).and_return(answer)

        expect { call }.to raise_error(Mitmachbox::Error)
        expect(ProjektPhase.unscoped.count).to eq 1
      end
    end
  end

  describe "when the platform does not answer (timeout)" do
    let(:sent_title) { [] }
    let(:successor) { { "id" => 61, "round_number" => 2 } }

    before do
      source_phase
      allow(surveys).to receive(:start_round) do |_source_id, title:|
        sent_title << title
        raise Mitmachbox::ConnectionError.new
      end
      allow(surveys).to receive(:find).with("7") do
        { "id" => 7, "round_number" => round_number,
          "series" => [{ "id" => 7, "round_number" => 1 }, successor].compact }
      end
      allow(surveys).to receive(:find).with(61) { { "id" => 61, "round_number" => 2, "title" => sent_title.first } }
    end

    it "binds the new phase to the round the platform did create when its title is the one this request sent" do
      phase = call

      expect(phase).to be_persisted
      expect(phase.reload.mitmachbox_survey_id).to eq "61"
      expect(ProjektPhase.unscoped.count).to eq 2
    end

    it "reports the number of that round" do
      service = described_class.new(source_phase: source_phase, acting_user: user)

      service.call

      expect(service.round_number).to eq 2
    end

    it "rolls back when the successor carries another title (a second admin's round)" do
      allow(surveys).to receive(:find).with(61) do
        { "id" => 61, "round_number" => 2, "title" => "Mitmachbox – Runde 2 (#999999)" }
      end

      expect { call }.to raise_error(Mitmachbox::ConnectionError)
      expect(ProjektPhase.unscoped.count).to eq 1
    end

    it "rolls back when the series has no successor" do
      allow(surveys).to receive(:find).with("7").and_return("id" => 7, "round_number" => 1,
                                                            "series" => [{ "id" => 7, "round_number" => 1 }])

      expect { call }.to raise_error(Mitmachbox::ConnectionError)
      expect(ProjektPhase.unscoped.count).to eq 1
    end

    it "rolls back when a visible phase already carries the successor" do
      create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: 61)

      expect { call }.to raise_error(Mitmachbox::ConnectionError)
      expect(ProjektPhase.unscoped.where(mitmachbox_survey_id: "61").count).to eq 1
    end

    it "raises the original error when the series cannot be read again" do
      allow(surveys).to receive(:find).with("7").and_raise(Mitmachbox::ConnectionError.new)

      expect { call }.to raise_error(Mitmachbox::ConnectionError)
      expect(ProjektPhase.unscoped.count).to eq 1
    end

    it "does not look for a successor after any other refusal" do
      allow(surveys).to receive(:start_round).and_raise(Mitmachbox::ValidationError.new(http_status: 422))

      expect { call }.to raise_error(Mitmachbox::ValidationError)
      expect(surveys).to have_received(:find).with("7").once
    end
  end

  describe "the projekt is touched once, after the commit" do
    it "leaves the projekt untouched during the platform call and touches it afterwards" do
      source_phase
      old = 1.day.ago.change(usec: 0)
      projekt.update_columns(updated_at: old)
      during = nil
      allow(surveys).to receive(:start_round) do
        during = Projekt.where(id: projekt.id).pick(:updated_at)
        { "id" => 61, "round_number" => 2 }
      end

      call

      expect(during).to eq old
      expect(projekt.reload.updated_at).to be > old
    end
  end
end

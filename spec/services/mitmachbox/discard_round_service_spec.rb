require "rails_helper"

describe Mitmachbox::DiscardRoundService do
  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys) }
  let(:client) { instance_double(Mitmachbox::Client, surveys: surveys) }
  let(:user) { create(:administrator).user }
  let(:projekt) { create(:projekt) }
  let!(:previous_phase) { create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: 7) }
  let!(:phase) { create(:mitmachbox_phase, projekt: projekt, mitmachbox_survey_id: 8) }
  let(:survey) { { "id" => 8, "round_number" => 2, "previous_round_id" => 7 } }

  before do
    # error.rb defines the whole error family; Zeitwerk only knows it by Mitmachbox::Error.
    Mitmachbox::Error
    allow(Mitmachbox::Client).to receive(:new).with(acting_user: user).and_return(client)
    allow(surveys).to receive(:find).with("8").and_return(survey)
  end

  def call
    described_class.call(phase: phase, acting_user: user)
  end

  it "discards the round on the platform, hides the phase, clears its survey id and returns the previous phase" do
    expect(surveys).to receive(:discard_round).with("8").and_return(nil)

    expect(call).to eq previous_phase

    expect(ProjektPhase.where(id: phase.id)).to be_empty
    hidden = ProjektPhase.unscoped.find(phase.id)
    expect(hidden.mitmachbox_survey_id).to be_nil
    expect(hidden.hidden_at).to be_present
  end

  it "reports the number of the discarded round" do
    allow(surveys).to receive(:discard_round)
    service = described_class.new(phase: phase, acting_user: user)

    service.call

    expect(service.round_number).to eq 2
  end

  it "returns nil when the previous round has no phase in this projekt" do
    survey["previous_round_id"] = 99
    allow(surveys).to receive(:discard_round)

    expect(call).to be_nil
    expect(ProjektPhase.where(id: phase.id)).to be_empty
  end

  it "does not return a phase of another projekt that carries the previous round" do
    previous_phase.update_columns(projekt_id: create(:projekt).id)
    allow(surveys).to receive(:discard_round)

    expect(call).to be_nil
  end

  it "leaves the phase unchanged and re-raises when the platform refuses" do
    allow(surveys).to receive(:discard_round)
      .and_raise(Mitmachbox::ConflictError.new(http_status: 409, api_code: "round_not_discardable"))

    expect { call }.to raise_error(Mitmachbox::ConflictError)

    expect(phase.reload.mitmachbox_survey_id).to eq "8"
    expect(phase.hidden_at).to be_nil
  end

  it "clears the survey id and hides the phase together: when hiding fails the id stays" do
    allow(surveys).to receive(:discard_round)
    allow(phase).to receive(:hide).and_raise(ActiveRecord::StatementInvalid, "boom")

    expect { call }.to raise_error(ActiveRecord::StatementInvalid)

    expect(ProjektPhase.unscoped.find(phase.id).mitmachbox_survey_id).to eq "8"
  end
end

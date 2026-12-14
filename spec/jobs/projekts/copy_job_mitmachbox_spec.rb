require "rails_helper"

describe Projekts::CopyJob, "Mitmachbox surveys" do
  let(:author) { create(:user) }
  let(:source) { create(:projekt) }
  let!(:source_phase) { create(:mitmachbox_phase, projekt: source, mitmachbox_survey_id: 7) }
  let(:copy) do
    Projekt.create!(
      name: "Copy of source", author: author, activated: false,
      copied_from_projekt_id: source.id, copy_status: "processing"
    )
  end

  let(:copied_phase) { copy.reload.projekt_phases.find_by(type: "ProjektPhase::MitmachboxPhase") }

  def run_job
    described_class.perform_now(source.id, copy.id)
  end

  before do
    # error.rb defines the whole error family; Zeitwerk only knows it by Mitmachbox::Error.
    Mitmachbox::Error
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::CreateRemoteSurveyService).to receive(:call)
    allow(Mitmachbox::CopyRemoteSurveyService).to receive(:call)
  end

  it "copies the source phase's survey for the copied Mitmachbox phase, acting as the copy's author" do
    run_job

    expect(copy.reload.copy_status).to eq("completed")
    expect(copied_phase).to be_present
    expect(copied_phase.id).not_to eq(source_phase.id)
    expect(Mitmachbox::CopyRemoteSurveyService).to have_received(:call)
      .once.with(source_phase: source_phase, copy_phase: copied_phase, acting_user: author)
    expect(Mitmachbox::CreateRemoteSurveyService).not_to have_received(:call)
  end

  it "pairs each copied phase with its own source phase" do
    second_source = create(:mitmachbox_phase, projekt: source, mitmachbox_survey_id: 8)
    pairs = []
    allow(Mitmachbox::CopyRemoteSurveyService).to receive(:call) do |source_phase:, copy_phase:, **|
      pairs << [source_phase.mitmachbox_survey_id, copy_phase.projekt_id]
    end

    run_job

    expect(pairs).to contain_exactly(["7", copy.id], ["8", copy.id])
    expect(second_source).to be_persisted
  end

  it "falls back to an empty survey when copying fails" do
    allow(Mitmachbox::CopyRemoteSurveyService).to receive(:call)
      .and_raise(Mitmachbox::ForbiddenError.new(http_status: 403, api_code: "foreign_project"))
    allow(Rails.logger).to receive(:warn)

    run_job

    expect(copy.reload.copy_status).to eq("completed")
    expect(Mitmachbox::CreateRemoteSurveyService).to have_received(:call)
      .once.with(projekt_phase: copied_phase, acting_user: author)
    expect(Rails.logger).to have_received(:warn).with(/\[Mitmachbox\].*survey copy.*phase #{copied_phase.id}/)
  end

  it "creates an empty survey when the source phase has none" do
    source_phase.update_columns(mitmachbox_survey_id: nil)

    run_job

    expect(copy.reload.copy_status).to eq("completed")
    expect(Mitmachbox::CopyRemoteSurveyService).not_to have_received(:call)
    expect(Mitmachbox::CreateRemoteSurveyService).to have_received(:call)
      .once.with(projekt_phase: copied_phase, acting_user: author)
  end

  it "keeps the copy completed when the copy and the fallback both fail" do
    allow(Mitmachbox::CopyRemoteSurveyService).to receive(:call).and_raise(Mitmachbox::ConnectionError, "down")
    allow(Mitmachbox::CreateRemoteSurveyService).to receive(:call).and_raise(Mitmachbox::ConnectionError, "down")

    run_job

    expect(copy.reload.copy_status).to eq("completed")
    expect(copied_phase.mitmachbox_survey_id).to be_blank
  end

  it "keeps the copy completed on an unexpected error from the survey copy" do
    allow(Mitmachbox::CopyRemoteSurveyService).to receive(:call).and_raise(NoMethodError, "boom")

    run_job

    expect(copy.reload.copy_status).to eq("completed")
    expect(Mitmachbox::CreateRemoteSurveyService).not_to have_received(:call)
  end

  it "leaves the copy completed when the platform is unreachable" do
    allow(Mitmachbox::CopyRemoteSurveyService).to receive(:call)
      .and_raise(Mitmachbox::ConnectionError, "down")
    allow(Mitmachbox::CreateRemoteSurveyService).to receive(:call)
      .and_raise(Mitmachbox::ConnectionError, "down")
    allow(Rails.logger).to receive(:warn)

    run_job

    expect(copy.reload.copy_status).to eq("completed")
    expect(copy.copy_data).to be_blank
    expect(copied_phase.mitmachbox_survey_id).to be_blank
    # Once for the refused copy, once for the deferred fallback.
    expect(Rails.logger).to have_received(:warn).with(/\[Mitmachbox\].*phase #{copied_phase.id}/).twice
  end

  it "carries on with the next phase after one fails" do
    second = create(:mitmachbox_phase, projekt: source, mitmachbox_survey_id: nil)
    calls = 0
    allow(Mitmachbox::CopyRemoteSurveyService).to receive(:call).and_raise(Mitmachbox::ConnectionError, "down")
    allow(Mitmachbox::CreateRemoteSurveyService).to receive(:call) do
      calls += 1
      raise Mitmachbox::ConnectionError, "down" if calls == 1
    end

    run_job

    expect(calls).to eq(2)
    expect(second).to be_persisted
    expect(copy.reload.copy_status).to eq("completed")
  end

  it "keeps the copy completed on an unexpected error from the survey call" do
    allow(Mitmachbox::CreateRemoteSurveyService).to receive(:call).and_raise(NoMethodError, "boom")

    run_job

    expect(copy.reload.copy_status).to eq("completed")
  end

  it "does nothing when Mitmachbox is not configured" do
    allow(Mitmachbox).to receive(:configured?).and_return(false)

    run_job

    expect(copy.reload.copy_status).to eq("completed")
    expect(Mitmachbox::CreateRemoteSurveyService).not_to have_received(:call)
  end

  it "skips and logs when the copy has no author" do
    copy.update_columns(author_id: nil)
    allow(Rails.logger).to receive(:warn)

    run_job

    expect(Mitmachbox::CreateRemoteSurveyService).not_to have_received(:call)
    expect(Rails.logger).to have_received(:warn).with(/\[Mitmachbox\].*no author/)
  end

  it "does not create surveys when the copy fails" do
    allow(Projekts::CopyService).to receive(:call).and_raise(StandardError, "boom")

    run_job

    expect(copy.reload.copy_status).to eq("failed")
    expect(Mitmachbox::CreateRemoteSurveyService).not_to have_received(:call)
  end
end

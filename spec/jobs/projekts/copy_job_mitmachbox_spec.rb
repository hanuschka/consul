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
  end

  it "creates an empty survey for the copied Mitmachbox phase, acting as the copy's author" do
    run_job

    expect(copy.reload.copy_status).to eq("completed")
    expect(copied_phase).to be_present
    expect(copied_phase.id).not_to eq(source_phase.id)
    expect(Mitmachbox::CreateRemoteSurveyService).to have_received(:call)
      .once.with(projekt_phase: copied_phase, acting_user: author)
  end

  it "leaves the copy completed when the platform is unreachable" do
    allow(Mitmachbox::CreateRemoteSurveyService).to receive(:call)
      .and_raise(Mitmachbox::ConnectionError, "down")
    allow(Rails.logger).to receive(:warn)

    run_job

    expect(copy.reload.copy_status).to eq("completed")
    expect(copy.copy_data).to be_blank
    expect(copied_phase.mitmachbox_survey_id).to be_blank
    expect(Rails.logger).to have_received(:warn).with(/\[Mitmachbox\].*phase #{copied_phase.id}/)
  end

  it "carries on with the next phase after one fails" do
    second = create(:mitmachbox_phase, projekt: source, mitmachbox_survey_id: nil)
    calls = 0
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

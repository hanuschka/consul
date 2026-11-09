require "rails_helper"

describe "mitmachbox:link_projects" do
  let(:task) { Rake::Task["mitmachbox:link_projects"] }
  let(:admin) { create(:administrator).user }
  let!(:first_phase) { create(:mitmachbox_phase, mitmachbox_survey_id: 11) }
  let!(:second_phase) { create(:mitmachbox_phase, mitmachbox_survey_id: 12) }
  let!(:phase_without_survey) { create(:mitmachbox_phase, mitmachbox_survey_id: nil) }

  before do
    Mitmachbox::Error # error subclasses live in error.rb and only autoload through their base class
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    task.reenable
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("ACTING_USER_ID").and_return(admin.id.to_s)
    allow(ENV).to receive(:[]).with("DRY_RUN").and_return(nil)
  end

  it "syncs every phase with a survey and reports ok, error and a summary" do
    error = Mitmachbox::ValidationError.new("nope", api_code: "invalid_project")
    allow(Mitmachbox::SyncRemoteSurveyService).to receive(:call)
      .with(projekt_phase: first_phase, acting_user: admin).and_return(ServiceResult.success)
    allow(Mitmachbox::SyncRemoteSurveyService).to receive(:call)
      .with(projekt_phase: second_phase, acting_user: admin).and_return(ServiceResult.failure(error: error))

    expect { task.invoke }.to output(
      /phase #{first_phase.id} survey 11: ok\n.*phase #{second_phase.id} survey 12: error invalid_project\n.*linked 1, failed 1/m
    ).to_stdout
  end

  it "does not list or sync phases without a survey" do
    allow(Mitmachbox::SyncRemoteSurveyService).to receive(:call).and_return(ServiceResult.success)

    expect { task.invoke }.not_to output(/phase #{phase_without_survey.id} /).to_stdout
    expect(Mitmachbox::SyncRemoteSurveyService).to have_received(:call).twice
  end

  it "falls back to the error class when the error has no api code" do
    allow(Mitmachbox::SyncRemoteSurveyService).to receive(:call)
      .and_return(ServiceResult.failure(error: Mitmachbox::ConnectionError.new("down")))

    expect { task.invoke }.to output(/error Mitmachbox::ConnectionError/).to_stdout
  end

  it "makes no service call on a dry run" do
    allow(ENV).to receive(:[]).with("DRY_RUN").and_return("1")
    allow(Mitmachbox::SyncRemoteSurveyService).to receive(:call)

    expect { task.invoke }.to output(/survey 11: dry-run\n.*survey 12: dry-run/m).to_stdout
    expect(Mitmachbox::SyncRemoteSurveyService).not_to have_received(:call)
  end

  it "aborts without ACTING_USER_ID" do
    allow(ENV).to receive(:[]).with("ACTING_USER_ID").and_return(nil)

    expect { task.invoke }.to raise_error(SystemExit).and output(/ACTING_USER_ID is required/).to_stderr
  end

  it "aborts when the acting user is not an administrator" do
    allow(ENV).to receive(:[]).with("ACTING_USER_ID").and_return(create(:user).id.to_s)

    expect { task.invoke }.to raise_error(SystemExit).and output(/not an administrator/).to_stderr
  end

  it "aborts when Mitmachbox is not configured, also on a dry run, and never calls the service" do
    allow(Mitmachbox).to receive(:configured?).and_return(false)
    allow(ENV).to receive(:[]).with("DRY_RUN").and_return("1")
    allow(Mitmachbox::SyncRemoteSurveyService).to receive(:call)

    expect { task.invoke }.to raise_error(SystemExit).and output(/Mitmachbox is not configured/).to_stderr
    expect(Mitmachbox::SyncRemoteSurveyService).not_to have_received(:call)
  end
end

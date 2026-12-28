require "rails_helper"

describe "mitmachbox:link_projects" do
  let(:task) { Rake::Task["mitmachbox:link_projects"] }
  let(:admin) { create(:administrator).user }
  let!(:first_phase) do
    create(:mitmachbox_phase, mitmachbox_survey_id: 11,
                              start_date: Date.new(2026, 11, 1), end_date: Date.new(2026, 11, 5))
  end
  let!(:second_phase) do
    create(:mitmachbox_phase, mitmachbox_survey_id: 12,
                              start_date: Date.new(2026, 11, 2), end_date: Date.new(2026, 12, 31))
  end
  let!(:phase_without_survey) { create(:mitmachbox_phase, mitmachbox_survey_id: nil) }
  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys) }
  let(:client) { instance_double(Mitmachbox::Client, surveys: surveys) }

  before do
    Mitmachbox::Error # error subclasses live in error.rb and only autoload through their base class
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).with(acting_user: admin).and_return(client)
    task.reenable
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("ACTING_USER_ID").and_return(admin.id.to_s)
    allow(ENV).to receive(:[]).with("DRY_RUN").and_return(nil)
    allow(ENV).to receive(:[]).with("SYNC_DATES").and_return(nil)
  end

  def remote(state:, starts_on:, ends_on:, published: true)
    { "id" => 1, "state" => state, "starts_on" => starts_on, "ends_on" => ends_on,
      "current_version_id" => (published ? 5 : nil) }
  end

  def capture_stdout
    original = $stdout
    $stdout = StringIO.new
    yield
    $stdout.string
  ensure
    $stdout = original
  end

  it "says in its description to deploy the platform first and to run DRY_RUN first" do
    expect(task.comment).to include("Deploy the platform first").and include("DRY_RUN=1 first")
  end

  describe "a real run" do
    it "links every phase with a survey (title and project only) and reports ok, error and a summary" do
      error = Mitmachbox::ValidationError.new("nope", api_code: "invalid_project")
      allow(Mitmachbox::SyncRemoteSurveyService).to receive(:call)
        .with(projekt_phase: first_phase, acting_user: admin, include_schedule: false)
        .and_return(ServiceResult.success)
      allow(Mitmachbox::SyncRemoteSurveyService).to receive(:call)
        .with(projekt_phase: second_phase, acting_user: admin, include_schedule: false)
        .and_return(ServiceResult.failure(error: error))

      expect { task.invoke }.to output(
        /phase #{first_phase.id} survey 11: ok\n.*phase #{second_phase.id} survey 12: error invalid_project\n.*linked 1, failed 1/m
      ).to_stdout
    end

    it "sends the run dates too with SYNC_DATES=1" do
      allow(ENV).to receive(:[]).with("SYNC_DATES").and_return("1")
      allow(Mitmachbox::SyncRemoteSurveyService).to receive(:call).and_return(ServiceResult.success)

      expect { task.invoke }.to output(/linked 2, failed 0/).to_stdout
      expect(Mitmachbox::SyncRemoteSurveyService).to have_received(:call)
        .with(projekt_phase: first_phase, acting_user: admin, include_schedule: true)
    end

    it "counts a survey of a foreign platform project as failed: its project stays unlinked" do
      allow(Mitmachbox::SyncRemoteSurveyService).to receive(:call)
        .and_return(ServiceResult.new(success: true, note: :foreign_project))

      expect { task.invoke }.to output(/survey 11: error foreign_project\n.*linked 0, failed 2/m).to_stdout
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
  end

  describe "a dry run" do
    before do
      allow(ENV).to receive(:[]).with("DRY_RUN").and_return("1")
      allow(Mitmachbox::SyncRemoteSurveyService).to receive(:call)
      travel_to Date.new(2026, 11, 9)
    end

    it "reads every survey, shows state and current dates, and syncs nothing" do
      allow(surveys).to receive(:find).with("11")
        .and_return(remote(state: "open", starts_on: "2026-11-01", ends_on: nil))
      allow(surveys).to receive(:find).with("12")
        .and_return(remote(state: "draft", starts_on: nil, ends_on: "2026-12-31"))

      output = capture_stdout { task.invoke }

      expect(output).to include("phase #{first_phase.id} survey 11: dry-run state=open starts_on=2026-11-01 ends_on=-\n")
      expect(output).to include("phase #{second_phase.id} survey 12: dry-run state=draft starts_on=- ends_on=2026-12-31\n")
      expect(output).to include("DRY RUN, nothing synced\nchecked 2, failed 0")
      expect(output).not_to include("linked")
      expect(Mitmachbox::SyncRemoteSurveyService).not_to have_received(:call)
    end

    it "shows the proposed dates and the state changes they would cause with SYNC_DATES=1" do
      allow(ENV).to receive(:[]).with("SYNC_DATES").and_return("1")
      allow(surveys).to receive(:find).with("11")
        .and_return(remote(state: "open", starts_on: "2026-11-01", ends_on: nil))
      allow(surveys).to receive(:find).with("12")
        .and_return(remote(state: "draft", starts_on: nil, ends_on: nil))

      output = capture_stdout { task.invoke }

      expect(output).to include(
        "phase #{first_phase.id} survey 11: dry-run state=open starts_on=2026-11-01→2026-11-01 " \
        "ends_on=-→2026-11-05 will close\n"
      )
      expect(output).to include(
        "phase #{second_phase.id} survey 12: dry-run state=draft starts_on=-→2026-11-02 " \
        "ends_on=-→2026-12-31 will open\n"
      )
    end

    it "does not flag a draft without a published version or a survey the dates leave as it is" do
      allow(ENV).to receive(:[]).with("SYNC_DATES").and_return("1")
      allow(surveys).to receive(:find).with("11")
        .and_return(remote(state: "closed", starts_on: nil, ends_on: nil))
      allow(surveys).to receive(:find).with("12")
        .and_return(remote(state: "draft", starts_on: nil, ends_on: nil, published: false))

      expect(capture_stdout { task.invoke }).not_to match(/will (open|close)/)
    end

    it "reports a failed read with its code and counts it as failed" do
      allow(surveys).to receive(:find).with("11")
        .and_raise(Mitmachbox::NotFoundError.new(api_code: "not_found"))
      allow(surveys).to receive(:find).with("12").and_raise(Mitmachbox::ConnectionError.new("down"))

      expect { task.invoke }.to output(
        /survey 11: error not_found\n.*survey 12: error Mitmachbox::ConnectionError\n.*checked 0, failed 2/m
      ).to_stdout
    end
  end

  it "aborts without ACTING_USER_ID" do
    allow(ENV).to receive(:[]).with("ACTING_USER_ID").and_return(nil)

    expect { task.invoke }.to raise_error(SystemExit).and output(/ACTING_USER_ID is required/).to_stderr
  end

  it "aborts when the acting user is not an administrator" do
    allow(ENV).to receive(:[]).with("ACTING_USER_ID").and_return(create(:user).id.to_s)

    expect { task.invoke }.to raise_error(SystemExit).and output(/not an administrator/).to_stderr
  end

  it "aborts when Mitmachbox is not configured, also on a dry run, and never calls the platform" do
    allow(Mitmachbox).to receive(:configured?).and_return(false)
    allow(ENV).to receive(:[]).with("DRY_RUN").and_return("1")
    allow(Mitmachbox::SyncRemoteSurveyService).to receive(:call)

    expect { task.invoke }.to raise_error(SystemExit).and output(/Mitmachbox is not configured/).to_stderr
    expect(Mitmachbox::SyncRemoteSurveyService).not_to have_received(:call)
    expect(Mitmachbox::Client).not_to have_received(:new)
  end
end

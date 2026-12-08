require "rails_helper"

describe ApplicationJob do
  include ActiveJob::TestHelper

  def wrapper_for(job)
    ActiveJob::QueueAdapters::DelayedJobAdapter::JobWrapper.new(job.serialize)
  end

  def app_job_classes
    Dir[Rails.root.join("app/jobs/**/*.rb")].map do |path|
      path.delete_prefix("#{Rails.root.join("app/jobs")}/").delete_suffix(".rb").camelize.constantize
    end
  end

  describe "delayed_job limits" do
    before do
      stub_const("CappedSpecJob", Class.new(ApplicationJob) do
        self.max_run_time = 5.minutes
        self.max_attempts = 2

        def perform; end
      end)
    end

    it "serializes max_run_time as seconds and max_attempts into the job data" do
      expect(CappedSpecJob.new.serialize).to include("max_run_time" => 300, "max_attempts" => 2)
    end

    it "exposes both caps on the delayed_job wrapper" do
      wrapper = wrapper_for(CappedSpecJob.new)

      expect(wrapper.max_run_time).to eq(300)
      expect(wrapper.max_attempts).to eq(2)
    end

    it "leaves both out of the job data and nil on the wrapper for a job without caps" do
      job = Projekts::CopyJob.new(1)

      expect(job.serialize.keys).not_to include("max_run_time", "max_attempts")
      expect(wrapper_for(job).max_run_time).to be_nil
      expect(wrapper_for(job).max_attempts).to be_nil
    end

    it "serializes only the cap a job declares" do
      stub_const("RunTimeOnlySpecJob", Class.new(ApplicationJob) do
        self.max_run_time = 90.seconds

        def perform; end
      end)

      expect(RunTimeOnlySpecJob.new.serialize).to include("max_run_time" => 90)
      expect(RunTimeOnlySpecJob.new.serialize.keys).not_to include("max_attempts")
    end

    it "does not leak a subclass's caps to other jobs" do
      expect(ApplicationJob.max_run_time).to be_nil
      expect(ApplicationJob.max_attempts).to be_nil
    end

    it "gives the import execution a single attempt and the AI run time" do
      wrapper = wrapper_for(ProjektImports::ExecuteImportJob.new(1))

      expect(wrapper.max_attempts).to eq(1)
      expect(wrapper.max_run_time).to eq(18.minutes.to_i)
    end

    it "gives an AI job the 18 minutes of Ai::Settings::JOB_MAX_RUN_TIME" do
      expect(Ai::Settings::JOB_MAX_RUN_TIME).to eq(18.minutes)
      expect(wrapper_for(AiAnalytics::PollStatsRefresh.new(1)).max_run_time).to eq(1080)
      expect(wrapper_for(AiAnalytics::PollStatsRefresh.new(1)).max_attempts).to be_nil
    end
  end

  describe "retrying a missing WhatsApp credential" do
    it "declares a retry for Whatsapp::MissingCredentialsError" do
      expect(ApplicationJob.rescue_handlers.map(&:first)).to include("Whatsapp::MissingCredentialsError")
    end

    it "enqueues the job again instead of raising" do
      stub_const("MissingCredentialsSpecJob", Class.new(ApplicationJob) do
        def perform
          raise Whatsapp::MissingCredentialsError, "no credentials yet"
        end
      end)

      expect { MissingCredentialsSpecJob.perform_now }.to have_enqueued_job(MissingCredentialsSpecJob)
    end

    it "does not swallow other errors" do
      stub_const("FailingSpecJob", Class.new(ApplicationJob) do
        def perform
          raise ArgumentError, "boom"
        end
      end)

      expect { FailingSpecJob.perform_now }.to raise_error(ArgumentError, "boom")
    end
  end

  describe "queues" do
    let(:upload_jobs) { [CsvJobs::AddUsersToIndividualGroupValues] }
    let(:projekt_import_jobs) do
      [
        ProjektImports::ChatMessageJob,
        ProjektImports::ExecuteImportJob,
        ProjektImports::FromConsulProjektJob,
        ProjektImports::FromFileJob,
        ProjektImports::FromUrlJob,
        ProjektImports::PurgeOldImportsJob,
        PollQuestionImports::ExtractAndGenerateJob
      ]
    end

    it "runs the CSV user upload on the upload queue" do
      expect(upload_jobs.map { |job| job.new.queue_name }).to all(eq("upload"))
    end

    it "runs project and poll question imports on the projekt_imports queue" do
      expect(projekt_import_jobs.map { |job| job.new.queue_name }).to all(eq("projekt_imports"))
    end

    it "runs every other job on the default queue" do
      other_jobs = app_job_classes - upload_jobs - projekt_import_jobs

      expect(other_jobs).to include(Flags::NotifyModerationJob, Whatsapp::PurgeOldMessagesJob)
      expect(other_jobs.map { |job| job.new.queue_name }).to all(eq("default"))
    end
  end

  describe "WhatsApp priorities" do
    let(:reply_jobs) do
      [
        Whatsapp::ConfirmLinkReplyJob,
        Whatsapp::IngestWebhookJob,
        Whatsapp::ProcessInboundMessageJob
      ]
    end
    let(:bulk_jobs) do
      [
        Whatsapp::BroadcastProjektBatchJob,
        Whatsapp::BroadcastProjektJob,
        Whatsapp::NotifyPhaseDeadlineJob,
        Whatsapp::NotifyProposalStatusJob,
        Whatsapp::NotifyVotingPhaseJob,
        Whatsapp::PurgeOldMessagesJob
      ]
    end

    it "pins the two priority values" do
      expect(Whatsapp::REPLY_PRIORITY).to eq(-10)
      expect(Whatsapp::BULK_PRIORITY).to eq(20)
    end

    it "runs replies at the reply priority" do
      expect(reply_jobs.map { |job| job.new.priority }).to all(eq(Whatsapp::REPLY_PRIORITY))
    end

    it "runs broadcasts and purges at the bulk priority" do
      expect(bulk_jobs.map { |job| job.new.priority }).to all(eq(Whatsapp::BULK_PRIORITY))
    end
  end
end

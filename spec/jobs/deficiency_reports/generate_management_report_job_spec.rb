require "rails_helper"

describe DeficiencyReports::GenerateManagementReportJob do
  let(:profile) { create(:deficiency_report_report_profile) }
  let(:report) do
    DeficiencyReport::ManagementReport.create!(
      report_profile: profile, profile_name: profile.name, building_blocks: %w[incoming_and_closed],
      period_start: 7.days.ago, period_end: Time.current, status: :pending, deliver: true
    )
  end

  before do
    allow(DeficiencyReports::ManagementReports::Generate).to receive(:call) { |r| r.update!(status: :completed) }
    allow(DeficiencyReports::ManagementReports::Deliver).to receive(:call)
  end

  it "runs on the default queue with the long AI run time" do
    expect(described_class.new.queue_name).to eq "default"
    expect(described_class.max_run_time).to eq Ai::Settings::JOB_MAX_RUN_TIME
  end

  it "generates the report it is given" do
    described_class.perform_now(report.id)

    expect(DeficiencyReports::ManagementReports::Generate).to have_received(:call).with(report)
  end

  it "delivers a completed report that is meant to be sent" do
    described_class.perform_now(report.id)

    expect(DeficiencyReports::ManagementReports::Deliver).to have_received(:call).with(report)
  end

  it "does not deliver a report that was created for the archive only" do
    report.update!(deliver: false)

    described_class.perform_now(report.id)

    expect(DeficiencyReports::ManagementReports::Deliver).not_to have_received(:call)
  end

  it "does not deliver a report twice" do
    report.update!(sent_at: 1.hour.ago)

    described_class.perform_now(report.id)

    expect(DeficiencyReports::ManagementReports::Deliver).not_to have_received(:call)
  end

  it "does not deliver a report whose generation did not complete" do
    allow(DeficiencyReports::ManagementReports::Generate).to receive(:call) { |r| r.update!(status: :failed) }

    described_class.perform_now(report.id)

    expect(DeficiencyReports::ManagementReports::Deliver).not_to have_received(:call)
  end

  it "lets an error from the generation reach the job runner and delivers nothing" do
    allow(DeficiencyReports::ManagementReports::Generate).to receive(:call).and_raise(Faraday::TimeoutError)

    expect { described_class.perform_now(report.id) }.to raise_error(Faraday::TimeoutError)

    expect(DeficiencyReports::ManagementReports::Deliver).not_to have_received(:call)
  end

  it "fails for an unknown report" do
    expect { described_class.perform_now(0) }.to raise_error(ActiveRecord::RecordNotFound)
  end
end

require "rails_helper"

describe "deficiency_reports:archive_closed" do
  let(:task) { Rake::Task["deficiency_reports:archive_closed"] }
  let(:closed_status) { create(:deficiency_report_status, archive_reports: true) }
  let(:open_status) { create(:deficiency_report_status, archive_reports: false) }

  before { task.reenable }

  def report_with(status, changed_at)
    create(:deficiency_report, status: status).tap do |report|
      report.update_columns(status_changed_at: changed_at)
    end
  end

  it "archives reports that have been closed for more than seven days" do
    report = report_with(closed_status, 8.days.ago)

    task.invoke

    expect(report.reload.archived_at).to be_present
    expect(report).to be_archived
  end

  it "keeps reports that were closed within the last seven days" do
    report = report_with(closed_status, 6.days.ago)

    task.invoke

    expect(report.reload.archived_at).to be_nil
  end

  it "keeps old reports whose status does not close them" do
    report = report_with(open_status, 30.days.ago)

    task.invoke

    expect(report.reload.archived_at).to be_nil
  end

  it "does not move the archive date of a report that is already archived" do
    report = report_with(closed_status, 30.days.ago)
    archived_at = Time.zone.local(2026, 1, 5, 12)
    report.update_columns(archived_at: archived_at)

    task.invoke

    expect(report.reload.archived_at).to eq(archived_at)
  end
end

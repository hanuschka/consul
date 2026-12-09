require "rails_helper"

# config/schedule.rb runs NotificationServices::NewCommentsDeficiencyReportsNotification.call every
# day at 2 pm. It sends NotificationServiceMailer#new_comments_for_deficiency_report right away
# (deliver_now) for every Anliegen whose switch is on and that got comments since the last run.
describe "Daily run of the Anliegen new comments email" do
  let(:officer) { create(:deficiency_report_officer) }
  let(:report) do
    create(:deficiency_report, title: "Broken bench in the park", responsible: officer,
                               notify_officer_about_new_comments: true,
                               notified_officer_about_new_comments_datetime: 1.day.ago)
  end

  before { ActionMailer::Base.deliveries.clear }

  def run_as_scheduled
    NotificationServices::NewCommentsDeficiencyReportsNotification.call
  end

  def new_comments_for_deficiency_report_recipients
    ActionMailer::Base.deliveries.each do |mail|
      expect(mail.subject).to include("Broken bench in the park")
    end

    ActionMailer::Base.deliveries.flat_map(&:to)
  end

  it "mails the responsible officer about comments since the last run and remembers the run" do
    create(:comment, commentable: report)

    freeze_time do
      run_as_scheduled

      expect(new_comments_for_deficiency_report_recipients).to eq [officer.email]
      expect(report.reload.notified_officer_about_new_comments_datetime).to eq Time.current
    end
  end

  it "mails the group address and every member of a responsible group" do
    group = create(:deficiency_report_officer_group, default_email: "team@example.org")
    create(:deficiency_report_officer_group_assignment, officer: officer, officer_group: group)
    report.update!(responsible: group)
    create(:comment, commentable: report)

    run_as_scheduled

    expect(new_comments_for_deficiency_report_recipients).to match_array ["team@example.org", officer.email]
  end

  it "mails nobody when there is no comment since the last run, but moves the last run" do
    create(:comment, commentable: report, created_at: 2.days.ago)

    run_as_scheduled

    expect(new_comments_for_deficiency_report_recipients).to be_empty
    expect(report.reload.notified_officer_about_new_comments_datetime).to be_within(1.minute).of(Time.current)
  end

  it "mails nobody for an Anliegen whose switch is off" do
    report.update!(notify_officer_about_new_comments: false)
    create(:comment, commentable: report)

    run_as_scheduled

    expect(new_comments_for_deficiency_report_recipients).to be_empty
  end

  it "mails nobody when nobody is responsible" do
    report.update!(responsible: nil)
    create(:comment, commentable: report)

    run_as_scheduled

    expect(new_comments_for_deficiency_report_recipients).to be_empty
    expect(report.reload.notified_officer_about_new_comments_datetime).to be_within(1.minute).of(Time.current)
  end

  # pins today's behaviour: an Anliegen whose last run lies more than six days back is skipped and
  # its time is not moved, so it is never mailed again until somebody switches it off and on
  # (new_comments_deficiency_reports_notification.rb:29)
  it "skips an Anliegen whose last run is more than six days old, for good" do
    report.update!(notified_officer_about_new_comments_datetime: 8.days.ago)
    create(:comment, commentable: report)

    run_as_scheduled
    run_as_scheduled

    expect(new_comments_for_deficiency_report_recipients).to be_empty
    expect(report.reload.notified_officer_about_new_comments_datetime).to be < 7.days.ago
  end

  # pins today's behaviour: the switch without a time makes the whole run fail, so no other
  # Anliegen gets its mail either (new_comments_deficiency_reports_notification.rb:29)
  it "fails for an Anliegen whose switch is on without a time, and mails nobody after it" do
    create(:deficiency_report, notify_officer_about_new_comments: true,
                               notified_officer_about_new_comments_datetime: nil)
    create(:comment, commentable: report)

    expect { run_as_scheduled }.to raise_error(NoMethodError)
    expect(new_comments_for_deficiency_report_recipients).to be_empty
  end
end

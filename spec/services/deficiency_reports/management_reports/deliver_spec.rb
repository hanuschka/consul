require "rails_helper"

describe DeficiencyReports::ManagementReports::Deliver do
  include ActiveJob::TestHelper

  let(:officer) { create(:deficiency_report_officer) }
  let(:profile) do
    create(:deficiency_report_report_profile,
           recipient_user_ids: [officer.user_id], recipient_emails: ["buergermeister@example.org"])
  end
  let(:report) do
    DeficiencyReport::ManagementReport.create!(
      report_profile: profile, profile_name: profile.name, building_blocks: profile.building_blocks,
      period_start: 1.week.ago, period_end: Time.current, status: :completed, generated_at: Time.current
    )
  end

  it "mails each account recipient with the user passed along" do
    expect { described_class.call(report) }
      .to have_enqueued_mail(DeficiencyReportMailer, :management_report)
      .with(report, officer.user.email, officer.user)
  end

  it "mails each plain address without a user" do
    expect { described_class.call(report) }
      .to have_enqueued_mail(DeficiencyReportMailer, :management_report)
      .with(report, "buergermeister@example.org")
  end

  it "mails one address only once when it belongs to an account recipient too" do
    profile.update!(recipient_emails: [officer.user.email.upcase, "buergermeister@example.org"])

    expect { described_class.call(report) }
      .to have_enqueued_mail(DeficiencyReportMailer, :management_report).twice
  end

  it "skips account recipients without an email address" do
    officer.user.update_column(:email, "")

    expect { described_class.call(report) }
      .to have_enqueued_mail(DeficiencyReportMailer, :management_report).once
      .with(report, "buergermeister@example.org")
  end

  it "marks the report as sent" do
    freeze_time do
      expect { described_class.call(report) }.to change { report.reload.sent_at }.from(nil).to(Time.current)
    end
  end
end

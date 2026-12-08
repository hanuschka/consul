require "rails_helper"

describe Flags::NotifyModerationJob do
  let!(:flag) { Flag.create!(user: create(:user), flaggable: create(:proposal)) }

  def deliveries
    ActionMailer::Base.deliveries
  end

  before { deliveries.clear }

  it "mails the configured moderation address about the report" do
    set_setting("moderation.reports_notification_email", "moderation@beispiel.de")

    described_class.perform_now(flag.id)

    expect(deliveries.size).to eq 1
    expect(deliveries.first.to).to eq ["moderation@beispiel.de"]
    expect(deliveries.first.subject).to eq I18n.t("custom.moderation_mailer.flag_report.subject", locale: I18n.default_locale)
  end

  it "sends nothing while no address is configured" do
    set_setting("moderation.reports_notification_email", nil)

    described_class.perform_now(flag.id)

    expect(deliveries).to be_empty
  end

  it "treats a blank address like no address" do
    set_setting("moderation.reports_notification_email", "")

    described_class.perform_now(flag.id)

    expect(deliveries).to be_empty
  end

  it "sends nothing when the flag is gone by the time the job runs" do
    set_setting("moderation.reports_notification_email", "moderation@beispiel.de")
    flag_id = flag.id
    flag.destroy!

    expect { described_class.perform_now(flag_id) }.not_to raise_error

    expect(deliveries).to be_empty
  end
end

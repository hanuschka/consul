require "rails_helper"

describe Mitmachbox::Resources::NotificationSettings do
  let(:client) { instance_double(Mitmachbox::Client) }
  let(:notification_settings) { described_class.new(client) }

  it "reads the settings of the acting admin" do
    answer = { "alert_emails" => true, "weekly_report" => false, "email" => "a@example.org" }
    allow(client).to receive(:get).and_return(answer)

    expect(notification_settings.find).to eq(answer)
    expect(client).to have_received(:get).with("/membership", acting: true)
  end

  it "patches both switches" do
    allow(client).to receive(:patch).and_return({})

    notification_settings.update(alert_emails: true, weekly_report: false)

    expect(client).to have_received(:patch).with("/membership", body: { alert_emails: true, weekly_report: false })
  end

  it "omits a switch that is nil and keeps false" do
    allow(client).to receive(:patch).and_return({})

    notification_settings.update(weekly_report: false)
    expect(client).to have_received(:patch).with("/membership", body: { weekly_report: false })

    notification_settings.update(alert_emails: false)
    expect(client).to have_received(:patch).with("/membership", body: { alert_emails: false })
  end
end

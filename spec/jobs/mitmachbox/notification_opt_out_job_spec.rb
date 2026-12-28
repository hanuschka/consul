require "rails_helper"

# A Consul admin who loses the admin role stops getting box mails: the job
# switches both of their platform mail switches off.
describe Mitmachbox::NotificationOptOutJob do
  include ActiveJob::TestHelper

  let(:user) { create(:user) }
  let(:notification_settings) { instance_double(Mitmachbox::Resources::NotificationSettings, update: {}) }
  let(:client) { instance_double(Mitmachbox::Client, notification_settings: notification_settings) }
  let(:configured) { true }

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(configured)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
  end

  it "switches both mails off with a client acting as the former admin" do
    described_class.perform_now(user.id)

    expect(Mitmachbox::Client).to have_received(:new).with(acting_user: user)
    expect(notification_settings).to have_received(:update).with(alert_emails: false, weekly_report: false)
  end

  it "acts for a user that is gone by the user id alone" do
    described_class.perform_now(0)

    expect(Mitmachbox::Client).to have_received(:new) do |acting_user:|
      expect(acting_user.id).to eq 0
      expect(acting_user.name).to be_nil
      expect(acting_user.email).to be_nil
    end
    expect(notification_settings).to have_received(:update).with(alert_emails: false, weekly_report: false)
  end

  it "leaves the switches of a user who is an administrator again" do
    create(:administrator, user: user)

    described_class.perform_now(user.id)

    expect(notification_settings).not_to have_received(:update)
  end

  it "reports a platform error and does not raise it again" do
    error = Mitmachbox::ConnectionError.new("down")
    allow(notification_settings).to receive(:update).and_raise(error)
    allow(Mitmachbox::ErrorReporter).to receive(:report_exception)

    expect { described_class.perform_now(user.id) }.not_to raise_error
    expect(Mitmachbox::ErrorReporter).to have_received(:report_exception)
      .with(error, context: "notification_opt_out")
  end

  describe "when an administrator is removed" do
    let!(:administrator) { create(:administrator, user: user) }

    it "queues the job for the user" do
      expect { administrator.destroy! }.to have_enqueued_job(described_class).with(user.id)
    end

    context "without a configured Mitmachbox" do
      let(:configured) { false }

      it "queues nothing" do
        expect { administrator.destroy! }.not_to have_enqueued_job(described_class)
      end
    end
  end
end

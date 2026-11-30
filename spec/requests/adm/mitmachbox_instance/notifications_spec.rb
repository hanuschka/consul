require "rails_helper"

# The admin's own mail switches on the Hinweise tab: written to the platform
# with PATCH /membership as the acting Consul admin.
describe "Adm Mitmachbox instance notifications", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:settings) { { "alert_emails" => true, "weekly_report" => false, "email" => "anna@beispiel.de" } }
  let(:notification_settings) do
    instance_double(Mitmachbox::Resources::NotificationSettings, find: settings, update: settings)
  end
  let(:alerts) { instance_double(Mitmachbox::Resources::Alerts, list: { "data" => [] }) }
  let(:client) { instance_double(Mitmachbox::Client, alerts: alerts, notification_settings: notification_settings) }
  let(:configured) { true }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(configured)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def t_page(key, **options)
    I18n.t("adm.mitmachbox_instance.#{key}", locale: :de, **options)
  end

  it "writes both switches as the acting admin and returns to Hinweise with the saved note" do
    patch adm_mitmachbox_notifications_path, params: { alert_emails: "1", weekly_report: "0" }

    expect(Mitmachbox::Client).to have_received(:new).with(acting_user: admin)
    expect(notification_settings).to have_received(:update).with(alert_emails: true, weekly_report: false)
    expect(response).to redirect_to(adm_mitmachbox_alerts_path)
    expect(flash[:notice]).to eq t_page("notifications.saved")
  end

  it "leaves a switch that was not sent unchanged" do
    patch adm_mitmachbox_notifications_path, params: { weekly_report: "1" }

    expect(notification_settings).to have_received(:update).with(alert_emails: nil, weekly_report: true)
  end

  it "shows the existing German text when the admin has no email" do
    allow(notification_settings).to receive(:update)
      .and_raise(Mitmachbox::ValidationError.new(api_code: "email_required", http_status: 422))

    patch adm_mitmachbox_notifications_path, params: { alert_emails: "1", weekly_report: "1" }

    expect(response).to redirect_to(adm_mitmachbox_alerts_path)
    expect(flash[:alert]).to eq I18n.t("adm.projekts.mitmachbox.errors.email_required", locale: :de)
  end

  it "returns to Hinweise with an alert when the platform is down" do
    allow(notification_settings).to receive(:update).and_raise(Mitmachbox::ConnectionError, "down")

    patch adm_mitmachbox_notifications_path, params: { alert_emails: "0", weekly_report: "0" }

    expect(response).to redirect_to(adm_mitmachbox_alerts_path)
    expect(flash[:alert]).to be_present
  end

  it "is not available to a projekt manager" do
    login_as(create(:projekt_manager).user)

    patch adm_mitmachbox_notifications_path, params: { alert_emails: "1", weekly_report: "1" }

    expect(response).to redirect_to(root_path)
    expect(Mitmachbox::Client).not_to have_received(:new)
  end

  describe "without a configured Mitmachbox" do
    let(:configured) { false }

    it "writes nothing and returns to the page" do
      patch adm_mitmachbox_notifications_path, params: { alert_emails: "1", weekly_report: "1" }

      expect(response).to redirect_to(adm_mitmachbox_path)
      expect(Mitmachbox::Client).not_to have_received(:new)
    end
  end
end

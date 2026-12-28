require "rails_helper"

# The card Mitmachbox-Benachrichtigungen in the settings view of /account: the admin's own switches
# for the alert mails and the weekly report, read from the platform (GET
# /membership as the acting admin). Only administrators of an instance
# connected to the Mitmachbox see it; a failing read leaves the page usable.
describe "Account Mitmachbox notifications", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:settings) { { "alert_emails" => true, "weekly_report" => false, "email" => "anna@beispiel.de" } }
  let(:notification_settings) { instance_double(Mitmachbox::Resources::NotificationSettings, find: settings) }
  let(:client) { instance_double(Mitmachbox::Client, notification_settings: notification_settings) }
  let(:configured) { true }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(configured)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
  end

  def t_page(key, **options)
    I18n.t("adm.mitmachbox_instance.#{key}", locale: :de, **options)
  end

  def account_page(user)
    login_as(user)
    get account_path(view: "settings")
    Capybara.string(response.body)
  end

  it "shows the switches in their current state, where the mails go and the form back to the platform" do
    page = account_page(admin)

    expect(response).to have_http_status(:ok)
    expect(Mitmachbox::Client).to have_received(:new).with(acting_user: admin)
    expect(page).to have_css(".sidebar-card--title-text", text: t_page("notifications.title"))
    expect(page).to have_field(t_page("notifications.alert_emails"), checked: true)
    expect(page).to have_field(t_page("notifications.weekly_report"), checked: false)
    expect(page).to have_text(t_page("notifications.hint", email: "anna@beispiel.de"))
    expect(page).to have_css("form[action='#{adm_mitmachbox_notifications_path}'] input[type=submit]")
  end

  it "says the platform cannot be reached when the read fails, and the page stays" do
    allow(notification_settings).to receive(:find).and_raise(Mitmachbox::ApiError.new(http_status: 502))

    page = account_page(admin)

    expect(response).to have_http_status(:ok)
    expect(page).to have_css(".sidebar-card--title-text", text: t_page("notifications.title"))
    expect(page).to have_text(t_page("unavailable"))
    expect(page).not_to have_field("alert_emails")
  end

  it "is not shown to a projekt manager, and the platform is not asked" do
    page = account_page(create(:projekt_manager).user)

    expect(response).to have_http_status(:ok)
    expect(page).not_to have_text(t_page("notifications.title"))
    expect(Mitmachbox::Client).not_to have_received(:new)
  end

  context "without a configured Mitmachbox" do
    let(:configured) { false }

    it "is not shown to an administrator, and the platform is not asked" do
      page = account_page(admin)

      expect(page).not_to have_text(t_page("notifications.title"))
      expect(Mitmachbox::Client).not_to have_received(:new)
    end
  end
end

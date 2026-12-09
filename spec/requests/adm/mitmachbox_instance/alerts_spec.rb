require "rails_helper"

# The page Hinweise of the Mitmachbox area: the organisation's open alerts as
# the platform's scan found them. The admin's own mail switches are on /account
# (spec/requests/account_mitmachbox_notifications_spec.rb).
describe "Adm Mitmachbox instance alerts", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:alert_rows) do
    [
      { "kind" => "silent_box", "key" => "silent-1-never", "payload" => { "serial" => "0042", "hours" => 26 },
        "detected_at" => "2026-11-30T07:00:00Z" },
      { "kind" => "quiet_box", "key" => "quiet-2-9", "payload" => { "serial" => "0043", "responses_count" => 2, "days" => 7 } },
      { "kind" => "low_battery", "key" => "battery-3-20", "payload" => { "serial" => "0044", "battery_percent" => 14.6 } },
      { "kind" => "loan_ending", "key" => "loan-ending-4-14",
        "payload" => { "serial" => "0045", "last_day" => "2026-12-14", "days_left" => 14 } },
      { "kind" => "survey_closed", "key" => "closed-5-1",
        "payload" => { "title" => "Neuer Marktplatz", "responses_count" => 80, "closed_at" => "2026-11-29T10:00:00Z" } },
      { "kind" => "something_new", "key" => "new-6", "payload" => { "serial" => "0046" } }
    ]
  end
  let(:alerts_page) { { "data" => alert_rows, "meta" => { "page" => 1, "total_pages" => 1 } } }
  let(:alerts) { instance_double(Mitmachbox::Resources::Alerts, list: alerts_page) }
  let(:client) { instance_double(Mitmachbox::Client, alerts: alerts) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def page_body
    get adm_mitmachbox_alerts_path
    Capybara.string(response.body)
  end

  def t_page(key, **options)
    I18n.t("adm.mitmachbox_instance.#{key}", locale: :de, **options)
  end

  def alert_lines
    page_body.all(".mmb-instance-alerts li").map { |item| item.text.squish }
  end

  it "reads the first page of open alerts" do
    page_body

    expect(response).to have_http_status(:ok)
    expect(alerts).to have_received(:list).with(page: 1, per_page: 50)
  end

  it "says no answers only when the quiet box counted none, one answer in the singular" do
    alert_rows.replace([
      { "kind" => "quiet_box", "key" => "q-1",
        "payload" => { "serial" => "0050", "responses_count" => 0, "days" => 7 } },
      { "kind" => "quiet_box", "key" => "q-2",
        "payload" => { "serial" => "0051", "responses_count" => 1, "days" => 7 } }
    ])

    expect(alert_lines).to eq [
      "Box 0050 hat in den letzten 7 Tagen keine Antworten gezählt.",
      "Box 0051 hat in den letzten 7 Tagen nur 1 Antwort gezählt."
    ]
  end

  it "renders each kind's German line from the payload" do
    expect(alert_lines).to eq [
      "Box 0042 meldet sich seit 26 Stunden nicht.",
      "Box 0043 hat in den letzten 7 Tagen nur 2 Antworten gezählt.",
      "Akku von Box 0044 bei 15 %.",
      "Die Leihe von Box 0045 endet am 14.12.2026.",
      "Die Umfrage „Neuer Marktplatz“ ist beendet.",
      "Hinweis zur Box 0046."
    ]
  end

  it "renders values missing from the payload as a dash" do
    alert_rows.replace([{ "kind" => "low_battery", "payload" => {} },
                        { "kind" => "loan_ending", "payload" => { "serial" => "0045", "last_day" => "kaputt" } },
                        { "kind" => "something_new" }])

    expect(alert_lines).to eq ["Akku von Box – bei – %.", "Die Leihe von Box 0045 endet am –.", "Hinweis zur Box –."]
  end

  it "escapes a survey title from the platform" do
    alert_rows.replace([{ "kind" => "survey_closed", "payload" => { "title" => "<script>alert(1)</script>" } }])

    get adm_mitmachbox_alerts_path

    expect(response.body).not_to include("<script>alert(1)</script>")
    expect(response.body).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
  end

  it "shows an empty state when there is no open alert" do
    alert_rows.clear

    page = page_body

    expect(page).to have_css(".adm-empty-state .adm-empty-state__title", text: "Keine offenen Hinweise")
    expect(page).to have_css(".adm-empty-state .adm-empty-state__description", text: t_page("alerts.none_hint"))
    expect(page).not_to have_css(".mmb-instance-alerts")
  end

  it "shows unavailable for the list when its read fails" do
    allow(alerts).to receive(:list).and_raise(Mitmachbox::ConnectionError, "down")

    page = page_body

    expect(response).to have_http_status(:ok)
    expect(page).to have_text(t_page("unavailable"))
    expect(page).not_to have_css(".adm-empty-state")
  end

  it "marks Hinweise current" do
    expect(page_body).to have_css("nav.adm-menu li.active", text: t_page("pages.alerts"))
  end

  it "names the page once and points to the account for the mails in the hint next to the title" do
    page = page_body

    expect(page).to have_css("h1", text: t_page("pages.alerts"))
    expect(page).not_to have_css("h2", text: t_page("pages.alerts"))
    expect(page).to have_css(".adm-hint .adm-hint__text", text: t_page("alerts.hint"))
    expect(page).to have_css(".adm-hint .adm-hint__text a[href='#{account_path}']", text: t_page("alerts.mail_link"))
  end

  it "has no mail switches any more" do
    expect(page_body).not_to have_field("alert_emails")
  end
end

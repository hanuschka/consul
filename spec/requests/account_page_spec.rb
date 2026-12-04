require "rails_helper"

# "Mein Konto": the head with its marks and the side cards (rows with an arrow, the state
# of the verification first, switches that save at once, subscribed projects).
describe "Account page", type: :request do
  let(:user) { create(:user, first_name: "Anna", last_name: "Beispiel") }

  before { sign_in(user) }

  def page
    Nokogiri::HTML(response.body)
  end

  def card(title)
    page.css(".sidebar-card").find { |card| card.at_css(".sidebar-card--title-text")&.text&.strip == title }
  end

  def switch_names(card)
    card.css("input.js-livesubmit-checkbox-value").map { |input| input["name"] }
  end

  it "is headed by the name of the page, the notifications are a section of it" do
    get account_path

    expect(response).to have_http_status(:ok)
    expect(page.css("h1").map { |h| h.text.strip }).to eq([I18n.t("account.show.title")])
    expect(page.at_css("h2.accout-page-notifications-title").text.strip).to eq(I18n.t("notifications.index.title"))
    expect(page.at_css(".account-empty").text.strip).to eq(I18n.t("notifications.index.empty_notifications"))
    expect(page.at_css(".account-empty").parent.css(".callout")).to be_empty
  end

  it "offers unread and read as links of one navigation and marks the one shown" do
    get account_path(notifications: "read")

    links = page.css("main nav ul.menu.simple a")
    expect(links.map { |a| a["href"] }).to eq([account_path, account_path(notifications: "read")])
    expect(links.map { |a| a["aria-current"] }).to eq([nil, "true"])
    expect(page.css("main [role=tab], main [role=tablist]")).to be_empty
  end

  describe "the marks in the head" do
    it "stay away while the backend does not ask for them" do
      Setting["extra_fields.verification.show_data_completeness_status"] = ""
      Setting["extra_fields.verification.show_verification_status"] = ""

      get account_path

      expect(page.css(".users-profile-banner--state")).to be_empty
    end

    context "with both settings on" do
      before do
        Setting["extra_fields.verification.show_data_completeness_status"] = "active"
        Setting["extra_fields.verification.show_verification_status"] = "active"
      end

      it "name what is missing and lead to where it is given" do
        user.update_columns(date_of_birth: 30.years.ago, plz: nil, street_name: nil, street_number: nil,
                            city_name: "Musterstadt")

        get account_path

        open = page.css("a.users-profile-banner--state.-open")
        missing = [I18n.t("custom.account.show.state.address"), User.human_attribute_name(:plz)].join(", ")
        expect(open.first.text.squish)
          .to eq("#{I18n.t("custom.account.show.state.missing", fields: missing)} #{I18n.t("custom.account.show.state.add")}")
        expect(open.first["href"]).to eq(verification_path)
        expect(open.last.text.squish)
          .to eq("#{I18n.t("custom.account.show.not_verified_account")} #{I18n.t("custom.account.show.state.verify")}")
        expect(open.last["href"]).to eq(verification_path)
      end

      it "give the number where more than three things are missing" do
        user.update_columns(first_name: nil, last_name: nil, date_of_birth: nil, plz: nil,
                            street_name: nil, street_number: nil, city_name: nil)

        get account_path

        expect(page.at_css("a.users-profile-banner--state.-open").text.squish)
          .to eq("#{I18n.t("custom.account.show.state.missing_count", count: 7)} #{I18n.t("custom.account.show.state.add")}")
      end

      it "lead to the form of the account where the registration is the extended one" do
        Setting["extra_fields.registration.extended"] = "active"
        user.update_columns(plz: nil)

        get account_path

        expect(page.at_css("a.users-profile-banner--state.-open")["href"]).to eq(edit_details_account_path)
      end

      it "are green and no links once everything is there" do
        user.update_columns(date_of_birth: 30.years.ago, plz: 80331, street_name: "Weg", street_number: "1",
                            city_name: "Musterstadt", verified_at: Time.zone.local(2026, 12, 3))

        get account_path

        expect(page.css("a.users-profile-banner--state")).to be_empty
        expect(page.css("span.users-profile-banner--state.-ok").map { |s| s.text.squish })
          .to eq([I18n.t("custom.account.show.data_complete"), I18n.t("account.show.verified_account")])
      end

      it "do not name the fields of somebody else on the public profile" do
        other = create(:user, plz: nil)

        get user_path(other)

        expect(response).to have_http_status(:ok)
        expect(page.css("a.users-profile-banner--state")).to be_empty
        expect(page.at_css(".users-profile-banner--state.-open").text.squish)
          .to eq(I18n.t("custom.account.show.data_missing"))
      end
    end
  end

  describe "the card of the account settings" do
    it "has a row to the sign-in data and, apart and in red, the row that deletes the account" do
      get account_path

      rows = card(I18n.t("custom.users.settings")).css("a.account-row")
      expect(rows.map { |row| row["href"] }).to eq([edit_user_registration_path, users_registrations_delete_form_path])
      expect(rows.last["class"]).to include("-danger", "-apart")
      expect(page.css(".account-settings-actions .button")).to be_empty
    end
  end

  describe "the card of the verification" do
    let(:verification) { card(I18n.t("custom.account.show.verification_title")) }

    it "says first that the account is not verified, then leads on" do
      get account_path

      expect(verification.at_css(".account-state").text.strip).to eq(I18n.t("custom.account.show.verification_state.not_verified"))
      expect(verification.at_css("a.button")["href"]).to eq(verification_path)
    end

    it "says since when the account is verified and keeps the way to the data as a row" do
      user.update_columns(verified_at: Time.zone.local(2026, 12, 3))

      get account_path

      expect(verification.at_css(".account-state.-ok").text.strip).to eq(I18n.t("custom.account.show.verification_state.verified"))
      expect(verification.at_css(".account-note").text.strip).to eq(I18n.t("custom.account.show.verification_state.since", date: "3. December 2026"))
      expect(verification.css("a.button")).to be_empty
      expect(verification.at_css("a.account-row")["href"]).to eq(verification_path)
    end
  end

  describe "the settings" do
    it "are switches named by their setting, without a button to save" do
      user.update_columns(public_activity: true, newsletter: false)

      get account_path

      personal = card(I18n.t("custom.account.show.personal_settings"))
      notifications = card(I18n.t("custom.account.show.notifications"))

      expect(switch_names(personal)).to eq(
        %w[account[public_activity] account[public_interests] account[email_on_direct_message] account[show_in_users_overview]]
      )
      expect(switch_names(notifications)).to eq(
        %w[account[email_on_comment] account[email_on_comment_reply] account[newsletter]]
      )

      activity = personal.at_css("button[aria-pressed]")
      expect(activity["aria-pressed"]).to eq("true")
      expect(activity["aria-label"]).to eq(I18n.t("custom.account.settings.public_activity"))
      expect(notifications.css("button[aria-pressed]").last["aria-pressed"]).to eq("false")
      expect(page.css(".sidebar input[type=checkbox]")).to be_empty
      expect(page.css(".sidebar input[type=submit]")).to be_empty
    end

    it "save the one setting a switch sends" do
      user.update_columns(public_activity: false, newsletter: true)

      patch account_path, params: { account: { public_activity: "true" } }, xhr: true

      expect(response).to have_http_status(:ok)
      expect(user.reload.public_activity).to be(true)
      expect(user.newsletter).to be(true)
    end

    it "show those for the team only to the team" do
      get account_path
      expect(card(I18n.t("custom.account.show.admin_notifications"))).to be_nil

      sign_in(create(:administrator).user)
      get account_path

      expect(card(I18n.t("custom.account.show.admin_notifications")).css("button[aria-pressed]").size).to eq(7)
    end
  end

  describe "the card of the subscribed projects" do
    it "is one sentence and a way on while nothing is subscribed" do
      get account_path

      subscriptions = card(I18n.t("custom.account.show.projekt_subscriptions"))
      expect(subscriptions.at_css(".account-note").text.strip).to eq(I18n.t("custom.account.subscriptions.projekts.empty_short"))
      expect(subscriptions.at_css("a.account-row")["href"]).to eq(projekts_path)
    end
  end
end

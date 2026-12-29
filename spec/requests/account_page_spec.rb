require "rails_helper"

# "Mein Konto": the head with its marks and the links to the two views. The overview holds
# the notifications (one card of rows), the activity and the subscribed projects; the
# settings hold the cards (rows with an arrow, the state of the verification, switches that
# save at once).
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

  it "names whose profile it is on a public profile, in the page title and in the one main heading" do
    other = create(:user, username: "Berta Beispiel")

    get user_path(other)

    expect(response).to have_http_status(:ok)
    expect(page.at_css("title").text).to include(I18n.t("custom.users.show.title", name: "Berta Beispiel"))
    expect(page.css("h1").map { |h| h.text.strip }).to eq([I18n.t("custom.users.show.title", name: "Berta Beispiel")])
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

    links = page.css(".account-notifications-nav a")
    expect(links.map { |a| a["href"] }).to eq(
      [account_path(anchor: "benachrichtigungen"), account_path(notifications: "read", anchor: "benachrichtigungen")]
    )
    expect(links.map { |a| a["aria-current"] }).to eq([nil, "true"])
    expect(links.map { |a| a["class"] }).to all(include("js-account-notifications-view"))
    expect(page.css("main [role=tab], main [role=tablist]")).to be_empty
    expect(page.at_css(".account-empty").text.strip).to eq(I18n.t("custom.account.notifications.empty_read"))
  end

  describe "the two views" do
    def views
      page.css(".account-views--link").map { |a| [a["href"], a["aria-current"]] }
    end

    it "show notifications, activity and the subscribed projects on the overview" do
      get account_path

      expect(views).to eq([[account_path, "page"], [account_path(view: "settings"), nil]])
      expect(page.at_css("section#benachrichtigungen")).to be_present
      expect(page.css(".sidebar-card--title-text").map { |title| title.text.strip })
        .to eq([I18n.t("custom.account.show.projekt_subscriptions")])
    end

    it "show the cards of the settings on their own view, open on a phone" do
      get account_path(view: "settings")

      expect(views).to eq([[account_path, nil], [account_path(view: "settings"), "page"]])
      expect(page.at_css("h1").text.strip).to start_with(I18n.t("custom.account.show.views.settings"))
      expect(page.at_css("section#benachrichtigungen")).to be_nil
      expect(page.css(".account-settings .sidebar-card--title-text").map { |title| title.text.strip }).to eq(
        [I18n.t("custom.users.settings"), I18n.t("custom.account.show.verification_title"),
         I18n.t("custom.account.show.personal_settings"), I18n.t("custom.account.show.notifications")]
      )
      expect(page.css(".account-settings .sidebar-card.-collapsed-on-mobile")).to be_empty
    end

    it "come back to the settings after a save without scripts" do
      patch account_path, params: { account: { newsletter: "true" }, view: "settings" }

      expect(response).to redirect_to(account_path(view: "settings"))
      expect(user.reload.newsletter).to be(true)
    end

    it "are reached from the account menu of the header" do
      get root_path

      links = page.css(".flyout-item--link").map { |a| a["href"] }
      expect(links).to include(account_path(anchor: "benachrichtigungen"), account_path(view: "settings"))
    end
  end

  describe "the notifications" do
    let(:proposal) { create(:proposal, title: "A bench at the pond") }

    def chips(selector)
      page.css("#{selector} .account-count").map { |chip| chip.text.squish }
    end

    context "with two unread and one read" do
      let!(:unread) do
        [Notification.create!(user: user, notifiable: proposal),
         Notification.create!(user: user, notifiable: create(:comment, commentable: proposal, body: "Thank you"))]
      end
      let!(:read) { Notification.create!(user: user, notifiable: create(:proposal), read_at: Time.current) }

      it "are rows of one list, with the numbers at both views, in the head and in the menu" do
        get account_path

        expect(chips(".account-notifications-nav")).to eq(%w[2 1])
        expect(chips(".account-views--link")).to eq(["2 #{I18n.t("custom.account.notifications.unread_sr_long")}"])
        expect(chips(".flyout-item--link").uniq).to eq(["2 #{I18n.t("custom.account.notifications.unread_sr")}"])
        expect(page.at_css(".account-empty")["hidden"]).to be_present

        rows = page.css("ul.account-notifications--list > li.account-notification.-unread")
        expect(rows.map { |row| row["id"] }).to eq(unread.reverse.map { |n| "notification_#{n.id}" })
        expect(rows.last.at_css("h3 a").text).to eq("A bench at the pond")
        expect(rows.last.at_css("h3 a")["href"]).to eq(notification_path(unread.first))
        expect(rows.first.at_css(".account-notification--body").text).to eq("Thank you")

        mark = rows.last.at_css("form.js-account-notification-mark")
        expect(mark["action"]).to eq(mark_as_read_notification_path(unread.first))
        expect(mark["data-remote"]).to eq("true")
        expect(mark.at_css("button")["aria-label"])
          .to eq(I18n.t("custom.account.notifications.mark_read_label", title: "A bench at the pond"))

        expect(page.css(".account-notifications--head > *").map(&:name)).to eq(%w[h2 nav])

        all = page.at_css("ul.account-notifications--list + .account-notifications--foot.js-account-mark-all")
        expect(all.at_css("form")["action"]).to eq(mark_all_as_read_notifications_path(to: "account"))
        expect(all["hidden"]).to be_nil
      end

      it "offer to mark a read one as unread in the view of the read ones" do
        get account_path(notifications: "read")

        rows = page.css("li.account-notification")
        expect(rows.map { |row| row["id"] }).to eq(["notification_#{read.id}"])
        expect(rows.first["class"]).not_to include("-unread")
        expect(rows.first.at_css("form")["action"]).to eq(mark_as_unread_notification_path(read))
        expect(page.css(".js-account-mark-all")).to be_empty
      end

      it "are all marked as read at once, and the citizen is back on the account" do
        put mark_all_as_read_notifications_path(to: "account")

        expect(response).to redirect_to(account_path)
        expect(flash[:notice]).to eq(I18n.t("custom.account.notifications.all_read"))
        expect(user.notifications.where(read_at: nil)).to be_empty
      end
    end

    it "show no number in the head and no way to mark all while nothing is unread" do
      get account_path

      expect(page.at_css(".account-views--link .account-count")["hidden"]).to be_present
      expect(page.css(".flyout-item--link .account-count").map { |chip| chip["hidden"] }).to all(be_present)
      expect(page.at_css(".account-notifications--foot.js-account-mark-all")["hidden"]).to be_present
      expect(page.at_css(".account-empty")["hidden"]).to be_nil
      expect(page.css(".account-notifications--list")).to be_empty
    end

    it "keep the old way back for the page of the notifications" do
      put mark_all_as_read_notifications_path

      expect(response).to redirect_to(notifications_path)
    end
  end

  describe "what the owner changes in the head" do
    it "is named at each button" do
      get account_path

      expect(page.at_css(".users-profile-banner--band-button").text.strip)
        .to eq(I18n.t("custom.account.show.head.change_background"))
      expect(page.at_css(".users-profile-banner--avatar-edit-button")["aria-label"])
        .to eq(I18n.t("custom.account.show.head.change_avatar"))
      expect(page.at_css(".js-account-username-edit-button")["aria-label"])
        .to eq(I18n.t("custom.account.show.head.change_username"))
    end

    it "is answered at the button itself once a new title picture is saved, without a message above it" do
      picture = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/clippy.jpg"), "image/jpeg")

      patch account_path, params: { account: { background_image: picture } }, xhr: true

      expect(response).to have_http_status(:ok)
      expect(user.reload.background_image).to be_attached
      expect(response.body).to include(
        %(App.AccountPage.pictureSaved("background", "#{I18n.t("custom.account.show.feedback.background_saved")}"))
      )
      expect(response.body).not_to include("toast")
    end

    it "refuses a title picture that cannot be resized" do
      picture = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/poi_category_icon.svg"),
                                             "image/svg+xml")

      patch account_path, params: { account: { background_image: picture } }, xhr: true

      expect(response).to have_http_status(:unprocessable_entity)
      expect(user.reload.background_image).not_to be_attached
    end

    it "carries the word the button shows then" do
      get account_path

      expect(page.at_css(".js-account-head")["data-saved-text"]).to eq I18n.t("custom.account.show.feedback.saved")
    end

    it "is answered with the new picture for the header once a new profile picture is saved" do
      picture = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/clippy.jpg"), "image/jpeg")

      patch account_path, params: { account: { image_attributes: { attachment: picture, user_id: user.id } } },
                          xhr: true

      expect(response).to have_http_status(:ok)
      expect(user.reload.image).to be_attached
      expect(response.body).to include(
        %(App.AccountPage.pictureSaved("avatar", "#{I18n.t("custom.account.show.feedback.avatar_saved")}"))
      )
      expect(response.body).not_to include("toast")
      expect(response.body).to match(%r{App\.AccountPage\.showHeaderPicture\("<img alt=.+/representations/.+clippy\.jpg})
    end

    it "leaves the picture in the header alone when the title picture changes" do
      picture = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/clippy.jpg"), "image/jpeg")

      patch account_path, params: { account: { background_image: picture } }, xhr: true

      expect(response.body).not_to include("showHeaderPicture")
    end

    it "stays silent in the answer of a switch, which says it in its own row" do
      patch account_path, params: { account: { newsletter: "true" } }, xhr: true

      expect(response.body).not_to include("toast")
    end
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
        expect(open.first["class"].split).to include("js-poll-gate-open")
        expect(open.first["aria-haspopup"]).to eq("dialog")
        expect(open.last["class"].split).not_to include("js-poll-gate-open")
        expect(open.last.text.squish)
          .to eq("#{I18n.t("custom.account.show.not_verified_account")} #{I18n.t("custom.account.show.state.verify")}")
        expect(open.last["href"]).to eq(verification_path)
      end

      it "open the window that asks for what is missing, and for nothing else" do
        user.update_columns(date_of_birth: 30.years.ago, plz: nil, street_name: nil, street_number: nil,
                            city_name: "Musterstadt")

        get account_path

        window = page.at_css("dialog.js-poll-gate#account-data-gate")
        expect(window.css("input[type='text']").map { |input| input["name"] })
          .to eq(%w[missing_data[street_name] missing_data[street_number] missing_data[plz]])
        expect(window.at_css("input[name='return_to']")["value"]).to eq(account_path)
        expect(page.css("dialog.js-poll-gate").size).to eq(1)
      end

      it "leave the address to the form where the instance keeps a register of addresses" do
        create(:registered_address)
        user.update_columns(first_name: nil, date_of_birth: 30.years.ago, plz: nil, street_name: nil,
                            street_number: nil, city_name: nil)

        get account_path

        window = page.at_css("dialog.js-poll-gate#account-data-gate")
        expect(window.css("input[type='text']").map { |input| input["name"] }).to eq(%w[missing_data[first_name]])
        expect(window.at_css(".dt-poll-gate--note.-after a")["href"]).to eq(verification_path)

        user.update_columns(first_name: "Anna")
        get account_path

        expect(page.at_css("dialog.js-poll-gate")).to be_nil
        mark = page.at_css("a.users-profile-banner--state.-open")
        expect(mark["class"].split).not_to include("js-poll-gate-open")
        expect(mark["aria-haspopup"]).to be_nil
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
        expect(page.at_css("dialog.js-poll-gate")).to be_nil
        expect(page.css("span.users-profile-banner--state.-ok").map { |s| s.text.squish })
          .to eq([I18n.t("custom.account.show.data_complete"), I18n.t("account.show.verified_account")])
      end

      it "do not name the fields of somebody else on the public profile" do
        other = create(:user, plz: nil)

        get user_path(other)

        expect(response).to have_http_status(:ok)
        expect(page.css("a.users-profile-banner--state")).to be_empty
        expect(page.at_css("dialog.js-poll-gate")).to be_nil
        expect(page.at_css(".users-profile-banner--states")).to be_nil
        expect(response.body).not_to include(I18n.t("custom.account.show.data_missing"))
      end
    end
  end

  describe "the card of the account settings" do
    it "has a row to the sign-in data and, apart and in red, the row that deletes the account" do
      get account_path(view: "settings")

      rows = card(I18n.t("custom.users.settings")).css("a.account-row")
      expect(rows.map { |row| row["href"] }).to eq([edit_user_registration_path, users_registrations_delete_form_path])
      expect(rows.last["class"]).to include("-danger", "-apart")
      expect(page.css(".account-settings-actions .button")).to be_empty
    end
  end

  describe "the card of the groups the team sets" do
    let(:group) { create(:individual_group, kind: "hard", name: "Council of citizens") }
    let!(:value) { create(:individual_group_value, individual_group: group, name: "Member 2026") }
    let(:groups) { card(I18n.t("custom.account.show.hard_user_groups_title")) }

    it "stays away for an account that is in none of them" do
      get account_path(view: "settings")

      expect(groups).to be_nil
    end

    it "names the group and the value the account is in" do
      user.individual_group_values << value

      get account_path(view: "settings")

      expect(groups.at_css(".options-group > label").text).to eq("Council of citizens")
      expect(groups.css(".checkbox-label").map { |label| label.text.strip }).to eq(["Member 2026"])
    end
  end

  describe "the card of the verification" do
    let(:verification) { card(I18n.t("custom.account.show.verification_title")) }

    it "says first that the account is not verified, then leads on" do
      get account_path(view: "settings")

      expect(verification.at_css(".account-state").text.strip).to eq(I18n.t("custom.account.show.verification_state.not_verified"))
      expect(verification.at_css("a.button")["href"]).to eq(verification_path)
    end

    it "says since when the account is verified and keeps the way to the data as a row" do
      user.update_columns(verified_at: Time.zone.local(2026, 12, 3))

      get account_path(view: "settings")

      expect(verification.at_css(".account-state.-ok").text.strip).to eq(I18n.t("custom.account.show.verification_state.verified"))
      expect(verification.at_css(".account-note").text.strip).to eq(I18n.t("custom.account.show.verification_state.since", date: "3. December 2026"))
      expect(verification.css("a.button")).to be_empty
      expect(verification.at_css("a.account-row")["href"]).to eq(verification_path)
    end
  end

  describe "the settings" do
    it "are switches named by their setting, without a button to save" do
      user.update_columns(public_activity: true, newsletter: false)

      get account_path(view: "settings")

      personal = card(I18n.t("custom.account.show.personal_settings"))
      notifications = card(I18n.t("custom.account.show.notifications"))

      expect(switch_names(personal)).to eq(
        %w[account[public_activity] account[public_interests] account[show_in_users_overview]]
      )
      expect(switch_names(notifications)).to eq(
        %w[account[email_on_comment] account[email_on_comment_reply] account[email_on_direct_message] account[newsletter]]
      )

      activity = personal.at_css("button[aria-pressed]")
      expect(activity["aria-pressed"]).to eq("true")
      expect(activity["aria-label"]).to eq(I18n.t("custom.account.settings.public_activity"))
      expect(notifications.css("button[aria-pressed]").last["aria-pressed"]).to eq("false")
      expect(page.css(".account-settings input[type=checkbox]")).to be_empty
      expect(page.css(".account-settings input[type=submit]")).to be_empty
      expect(personal.at_css(".js-account-switches")["data-saved-text"]).to eq(I18n.t("custom.account.show.feedback.saved"))
      expect(personal.css(".js-account-switch-status[hidden]").size).to eq(3)
    end

    it "save the one setting a switch sends" do
      user.update_columns(public_activity: false, newsletter: true)

      patch account_path, params: { account: { public_activity: "true" } }, xhr: true

      expect(response).to have_http_status(:ok)
      expect(user.reload.public_activity).to be(true)
      expect(user.newsletter).to be(true)
    end

    it "show those for the team only to the team" do
      get account_path(view: "settings")
      expect(card(I18n.t("custom.account.show.admin_notifications"))).to be_nil

      sign_in(create(:administrator).user)
      get account_path(view: "settings")

      expect(card(I18n.t("custom.account.show.admin_notifications")).css("button[aria-pressed]").size).to eq(8)
    end

    it "let the team switch on emails for new form entries" do
      staff = create(:administrator).user
      sign_in(staff)

      patch account_path, params: { account: { adm_email_on_new_formular_answer: "true" }, view: "settings" }

      expect(staff.reload.adm_email_on_new_formular_answer).to be(true)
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

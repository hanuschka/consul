require "rails_helper"

describe "Notification settings through the link in an email", type: :request do
  let(:user) do
    create(:user, email: "lena@example.org").tap do |user|
      user.update_columns(newsletter: true, subscriptions_token: "token-from-the-email")
    end
  end

  def switch_newsletter_off(token)
    patch subscriptions_path(token: token), params: { user: { newsletter: "0" } }
  end

  it "switches the newsletter off without signing in" do
    switch_newsletter_off(user.subscriptions_token)

    expect(user.reload.newsletter).to be false
    expect(response).to redirect_to(edit_subscriptions_path(token: "token-from-the-email"))
  end

  it "changes nothing with a wrong token", :show_exceptions do
    user

    switch_newsletter_off("wrong")

    expect(user.reload.newsletter).to be true
    expect(response).to have_http_status(:not_found)
  end

  it "leaves no subscription made without an account behind for the same address" do
    UnregisteredNewsletterSubscriber.create!(email: "lena@example.org", confirmed: true)

    switch_newsletter_off(user.subscriptions_token)

    expect(user.reload.newsletter).to be false
    expect(UnregisteredNewsletterSubscriber.count).to eq 0
  end

  # The page looks like the settings of "Mein Konto": two cards, switches that save at once.
  describe "the page" do
    def page
      Nokogiri::HTML(response.body)
    end

    def card(title)
      page.css(".sidebar-card").find { |card| card.at_css(".sidebar-card--title-text")&.text&.strip == title }
    end

    def open_page
      get edit_subscriptions_path(token: user.subscriptions_token)
    end

    it "has a title and one main heading" do
      open_page

      expect(response).to have_http_status(:ok)
      expect(page.at_css("title").text).to include(I18n.t("account.show.notifications"))
      expect(page.css("main h1").map { |heading| heading.text.strip }).to eq [I18n.t("account.show.notifications")]
      expect(page.css("main").size).to eq 1
    end

    it "offers every setting as a switch that saves with the key from the e-mail" do
      open_page

      switches = card(I18n.t("custom.account.show.notifications"))
      forms = switches.css("form.js-livesubmit-checkbox")

      expect(switches.css("input.js-livesubmit-checkbox-value").map { |input| input["name"] }).to eq %w[
        user[email_on_comment] user[email_on_comment_reply] user[email_on_direct_message]
        user[newsletter] user[email_digest]
      ]
      expect(forms.map { |form| form["action"] }.uniq).to eq [subscriptions_path(token: "token-from-the-email")]
      expect(forms.map { |form| form["data-remote"] }.uniq).to eq ["true"]
      expect(page.css("main input[type=checkbox], main input[type=submit]")).to be_empty
    end

    it "names a switch as in Mein Konto and says what is switched on" do
      open_page

      newsletter = card(I18n.t("custom.account.show.notifications")).css(".account-switch")[3]

      expect(newsletter.at_css(".account-switch--label").text).to eq I18n.t("custom.account.settings.newsletter")
      expect(newsletter.at_css("button")["aria-label"]).to eq I18n.t("custom.account.settings.newsletter")
      expect(newsletter.at_css("button")["aria-pressed"]).to eq "true"
      expect(page.at_css("main .js-account-live")["aria-live"]).to eq "polite"
    end

    it "saves a switch without signing in and stays on the page" do
      patch subscriptions_path(token: user.subscriptions_token),
            params: { user: { email_digest: "true" } }, xhr: true

      expect(response).to have_http_status(:no_content)
      expect(user.reload.email_digest).to be true
    end

    it "does not save a switch with a wrong token", :show_exceptions do
      user

      patch subscriptions_path(token: "wrong"), params: { user: { newsletter: "false" } }, xhr: true

      expect(response).to have_http_status(:not_found)
      expect(user.reload.newsletter).to be true
    end

    it "lists the subscribed projects with a way to cancel them all, not as the main action" do
      projekt = create(:projekt)
      ProjektSubscription.follow!(user: user, projekt: projekt)

      open_page

      projects = card(I18n.t("custom.account.subscriptions.projekts.title"))
      cancel = projects.at_css("form.subscriptions-page--cancel")

      expect(projects.css(".account-note").map { |note| note.text.strip }).to eq [
        I18n.t("custom.account.subscriptions.projekts.description"),
        I18n.t("custom.account.subscriptions.projekts.newsletter_note")
      ]
      expect(projects.css(".projekt-subscription-list--item").size).to eq 1
      expect(cancel["action"]).to eq cancel_projekts_subscriptions_path(token: "token-from-the-email")
      expect(cancel.at_css("input[name=_method]")["value"]).to eq "delete"
      expect(cancel.at_css("button")["class"].split).to include("button", "hollow", "expanded")
      expect(cancel.at_css("button").text.strip).to eq(
        I18n.t("custom.account.subscriptions.projekts.cancel_projekts_subscriptions_button")
      )
    end

    it "says how to subscribe a project while none is subscribed" do
      open_page

      projects = card(I18n.t("custom.account.subscriptions.projekts.title"))

      expect(projects.text).to include(I18n.t("custom.account.subscriptions.projekts.empty"))
      expect(projects.css(".account-note, form.subscriptions-page--cancel")).to be_empty
    end

    it "cancels all projects with the key and comes back to the page" do
      ProjektSubscription.follow!(user: user, projekt: create(:projekt))

      delete cancel_projekts_subscriptions_path(token: user.subscriptions_token)

      expect(ProjektSubscription.active_for_user(user)).to be_empty
      expect(response).to redirect_to(edit_subscriptions_path(token: "token-from-the-email"))
    end
  end
end

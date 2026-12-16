require "rails_helper"

describe "Private messages", type: :request do
  let(:page) { Capybara.string(response.body) }
  let(:receiver) { create(:user, username: "Anna Beispiel") }
  let(:sender) { create(:user) }
  let(:heading) { I18n.t("users.direct_messages.new.title", receiver: "Anna Beispiel") }

  # Creating a user resets the switch, whatever the factory says.
  def reception(user, value)
    user.update_columns(email_on_direct_message: value)
  end

  def expect_short_page(text)
    expect(page).to have_css("h1", count: 1)
    expect(page).to have_css(".auth-page-template--body h1", text: text)
    expect(page).to have_title(/#{Regexp.escape(text)}/)
    expect(page).to have_css(".auth-page-template--body a.back[href='#{user_path(receiver)}']")
    expect(page).to have_css("main .callout", count: 0)
  end

  before { reception(receiver, true) }

  it "asks a guest to sign in, as a sentence with both links" do
    get new_user_direct_message_path(receiver)

    expect_short_page(heading)
    expect(page).to have_css("p.auth-page-template--notice a[href='#{new_user_session_path}']")
    expect(page).to have_css("p.auth-page-template--notice a[href='#{new_user_registration_path}']")
    expect(page).to have_css("form.new_direct_message", count: 0)
  end

  it "brings a guest back to the message after signing in" do
    get new_user_direct_message_path(receiver)
    post user_session_path, params: { user: { login: sender.email, password: sender.password } }

    expect(response).to redirect_to(new_user_direct_message_path(receiver))
  end

  it "offers the form with a name above each field" do
    reception(sender, true)
    sign_in(sender)

    get new_user_direct_message_path(receiver)

    expect_short_page(heading)
    expect(page).to have_css("label.auth-page-template--field-label[for='direct_message_title']")
    expect(page).to have_css("label.auth-page-template--field-label[for='direct_message_body']")
    expect(page).to have_css("textarea#direct_message_body")
    expect(page).to have_button(I18n.t("users.direct_messages.new.submit_button"), class: "expanded")
    expect(page).to have_css(".auth-page-template--notice", count: 0)
  end

  it "says that the person takes no private messages" do
    reception(receiver, false)
    reception(sender, true)
    sign_in(sender)

    get new_user_direct_message_path(receiver)

    expect_short_page(heading)
    expect(page).to have_css("p.auth-page-template--notice",
                             text: I18n.t("users.direct_messages.new.direct_messages_bloqued"))
    expect(page).to have_css("form.new_direct_message", count: 0)
  end

  it "leads to the switch in the settings when the sender takes no private messages" do
    reception(sender, false)
    sign_in(sender)

    get new_user_direct_message_path(receiver)

    expect_short_page(heading)
    expect(page).to have_css("p.auth-page-template--notice a[href='#{account_path(view: "settings", anchor: "switch_email_on_direct_message")}']",
                             text: I18n.t("custom.users.settings"))
    expect(page).to have_css("form.new_direct_message", count: 0)
  end

  it "lets an administrator write to a person who takes no private messages" do
    reception(receiver, false)
    sign_in(create(:administrator).user)

    get new_user_direct_message_path(receiver)

    expect(page).to have_css("form.new_direct_message")
  end

  it "names the missing fields and keeps the form" do
    reception(sender, true)
    sign_in(sender)

    post user_direct_messages_path(receiver), params: { direct_message: { title: "", body: "" } }

    expect(page).to have_css(".auth-page-template--body #error_explanation")
    expect(page).to have_css("h1", count: 1, text: heading)
    expect(page).to have_css("form.new_direct_message textarea#direct_message_body")
  end

  it "shows the sent message with the person it went to" do
    reception(sender, true)
    sign_in(sender)

    post user_direct_messages_path(receiver),
         params: { direct_message: { title: "Rückfrage", body: "Erste Zeile

Zweite Zeile" } }
    message = DirectMessage.last

    expect(response).to redirect_to(user_direct_message_path(receiver, message))

    follow_redirect!

    expect_short_page("Rückfrage")
    expect(page).to have_css("p.auth-page-template--byline",
                             text: I18n.t("users.direct_messages.show.receiver", receiver: "Anna Beispiel"))
    expect(page).to have_css(".auth-page-template--message p", count: 2)
    expect(page).to have_css(".auth-page-template--message p p", count: 0)
  end
end

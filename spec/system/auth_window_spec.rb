require "rails_helper"

# Signing in on the page the visitor is on (CON-3642): the links of the notes open one window
# over the page; after the sign-in the visitor goes on where they were.
describe "Signing in inside the window on the same page", type: :system do
  let(:password) { "Aa12345678!" }
  let!(:user) { create(:user, password: password, password_confirmation: password) }
  let(:phase) { create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now) }
  let!(:proposal) { create(:proposal, projekt_phase: phase, title: "More trees on the square") }

  # The page scripts read the CSRF meta tag, which is only rendered with forgery protection on.
  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before do
    page.driver.browser.manage.window.resize_to(1200, 800)
    phase.projekt.update!(activated: true)
  end

  def open_window_from_support_note
    visit proposal_path(proposal)
    find("div.supports [type='submit']", match: :first).click
    within("div.participation-not-allowed", match: :first) { click_link I18n.t("users.signin") }

    expect(page).to have_css("dialog#auth-window[open]")
  end

  def fill_in_sign_in(password)
    within("#auth-window") do
      fill_in I18n.t("devise_views.sessions.new.login_label"), with: user.email
      fill_in I18n.t("devise_views.sessions.new.password_label"), with: password
      click_button I18n.t("devise_views.sessions.new.submit")
    end
  end

  it "signs in from the create button and opens the form for the new entry" do
    visit page_path(phase.projekt.page.slug)
    start_path = page.current_path

    find("a.new-resource-button", match: :first).click
    within(".new-resource-not-allowed-message", match: :first) { click_link I18n.t("users.signin") }

    expect(page).to have_css("dialog#auth-window[open]")
    expect(page).to have_current_path(start_path, ignore_query: true)
    expect(page.evaluate_script("document.activeElement.id")).to eq "auth-window_user_login"

    fill_in_sign_in(password)

    expect(page).to have_current_path(/proposals\/new/)
    expect(page).to have_no_css("dialog#auth-window", visible: :all)
  end

  it "signs in from the note of the support button and shows the same proposal signed in" do
    open_window_from_support_note
    fill_in_sign_in(password)

    expect(page).to have_no_css("dialog#auth-window", visible: :all)
    expect(page).to have_current_path(proposal_path(proposal))
    expect(page).to have_no_css("div.participation-not-allowed", visible: :all)
  end

  it "reports a wrong password in the window and keeps it open" do
    open_window_from_support_note
    fill_in_sign_in("falsch-Passwort1")

    within("dialog#auth-window[open]") do
      expect(page).to have_css(".js-auth-window-errors[role='alert']", text: "password")
      expect(page).to have_button(I18n.t("devise_views.sessions.new.submit"), disabled: false)
    end
    focus_on_report = "document.activeElement.classList.contains('js-auth-window-errors')"
    expect(page.evaluate_script(focus_on_report)).to be true
    expect(page).to have_current_path(proposal_path(proposal))

    fill_in_sign_in(password)

    expect(page).to have_no_css("dialog#auth-window", visible: :all)
    expect(page).to have_no_css("div.participation-not-allowed", visible: :all)
  end

  it "closes with Escape and gives the focus back to the link" do
    open_window_from_support_note

    find("#auth-window_user_login").send_keys(:escape)

    expect(page).to have_no_css("dialog#auth-window[open]")
    expect(page.evaluate_script("document.activeElement.classList.contains('js-auth-window')")).to be true
  end

  it "closes with the close button" do
    open_window_from_support_note

    find("#auth-window .js-dt-window-close").click

    expect(page).to have_no_css("dialog#auth-window[open]")
  end

  it "leads on to the SMS window from inside the sign-in window" do
    ProjektPhaseSetting.find_or_initialize_by(projekt_phase: phase, key: "feature.general.sms_login")
                       .update!(value: "active")

    open_window_from_support_note
    within("#auth-window .dt-poll-gate--other") { click_link I18n.t("sms_sign_in.hint.link") }

    expect(page).to have_css("dialog#sms-sign-in-modal[open]")
    expect(page).to have_no_css("dialog#auth-window[open]")
  end

  describe "on a phase that guests may take part in" do
    let(:take_part) { I18n.t("custom.devise_views.users.registrations.sign_in_guest.submit") }

    before { phase.update!(user_status: "guest") }

    def open_guest_window
      visit proposal_path(proposal)
      find("div.supports [type='submit']", match: :first).click
      within("div.participation-not-allowed", match: :first) do
        click_link I18n.t("custom.shared.participate_as_guest")
      end

      expect(page).to have_css("dialog#auth-window[open]")
    end

    it "takes part as a guest from the note and stays on the page" do
      open_guest_window

      expect(page.evaluate_script("document.activeElement.id")).to eq "auth-window_user_username"

      within("#auth-window") { click_button take_part }

      expect(page).to have_no_css("dialog#auth-window", visible: :all)
      expect(page).to have_current_path(proposal_path(proposal))
      expect(page).to have_no_css("div.participation-not-allowed", visible: :all)
      expect(User.where(guest: true).count).to eq 1
    end

    it "keeps the window when the form is refused" do
      # System specs switch the waiting time of the spam protection off; here it is the subject.
      allow(InvisibleCaptcha).to receive(:timestamp_threshold).and_call_original
      open_guest_window
      within("#auth-window") { click_button take_part }

      within("dialog#auth-window[open]") do
        expect(page).to have_css(".js-auth-window-errors[role='alert']",
                                 text: I18n.t("invisible_captcha.timestamp_error_message"))
        expect(page).to have_button(take_part, disabled: false)
      end
      expect(page.evaluate_script("document.activeElement.id")).to eq "auth-window-message"
      expect(page).to have_current_path(proposal_path(proposal))
      expect(User.where(guest: true).count).to eq 0
    end
  end

  it "signs in from the comment form and shows the same page signed in" do
    visit proposal_path(proposal)
    find(".dt-comment-gate--button", match: :first).click

    expect(page).to have_css("dialog#auth-window[open]")
    expect(page).to have_current_path(proposal_path(proposal))

    fill_in_sign_in(password)

    expect(page).to have_no_css("dialog#auth-window", visible: :all)
    expect(page).to have_current_path(proposal_path(proposal))
    expect(page).to have_no_css(".dt-comment-gate--button")
    expect(page).to have_css("form textarea[name='comment[body]']", visible: :all)
  end

  it "keeps the header button a link to the sign-in page" do
    visit proposal_path(proposal)

    login = I18n.t("devise_views.menu.login_items.login")
    within("header", match: :first) { click_link login, match: :first }

    expect(page).to have_current_path(new_user_session_path)
    expect(page).to have_css("h1")
    expect(page).to have_no_css("#auth-window", visible: :all)
  end

  describe "on a poll" do
    let(:voting_phase) { create(:voting_phase, active: true) }
    let(:poll) { voting_phase.poll.tap { |poll| poll.update!(live: true) } }
    let(:question) { create(:poll_question, poll: poll) }

    before do
      create(:poll_question_answer, question: question, title: "Yes")
      voting_phase.projekt.update!(activated: true)
    end

    it "opens straight from the line of a poll" do
      visit poll_path(poll.id)

      expect(page).to have_no_css("dialog.js-poll-gate", visible: :all)

      within(".dt-poll-gate-line") { click_link I18n.t("custom.polls.detail.access.sign_in") }

      expect(page).to have_css("dialog#auth-window[open]")
      expect(page).to have_current_path(poll_path(poll.id))

      fill_in_sign_in(password)

      expect(page).to have_no_css("dialog#auth-window", visible: :all)
      expect(page).to have_current_path(poll_path(poll.id))

      within("#poll_question_#{question.id}") { click_button "Yes" }

      expect(page).to have_css("#poll_question_#{question.id}_answers .js-question-answered")
    end

    it "opens straight when a visitor taps an answer" do
      visit poll_path(poll.id)
      find("#poll_question_#{question.id} .poll-question-list").click

      expect(page).to have_css("dialog#auth-window[open]")
      expect(page).to have_current_path(poll_path(poll.id))
      expect(page).to have_no_css("#poll_question_#{question.id}_answers .js-question-answered")
    end
  end

  describe "with an account that lacks the postcode the phase asks for" do
    before do
      create(:geozone, postal_codes: "80331")
      phase.update!(geozone_restricted: "only_citizens")
      user.update_columns(plz: nil, geozone_id: nil)
      login_as(user)
    end

    it "fills in the postcode in the window and can take part afterwards" do
      visit proposal_path(proposal)
      find("div.supports [type='submit']", match: :first).click
      within("div.participation-not-allowed", match: :first) do
        click_link I18n.t("custom.shared.enter_missing_user_data")
      end

      expect(page).to have_css("dialog#auth-window[open]")
      expect(page).to have_current_path(proposal_path(proposal))
      expect(page.evaluate_script("document.activeElement.id")).to eq "auth-window-plz"
      expect(page).to have_css("#auth-window label[for='auth-window-plz']",
                               text: I18n.t("custom.polls.detail.gate.data.plz"), visible: :visible)

      within("#auth-window") do
        fill_in I18n.t("custom.polls.detail.gate.data.plz"), with: "80331"
        click_button I18n.t("custom.polls.detail.gate.data.save")
      end

      expect(page).to have_no_css("dialog#auth-window", visible: :all)
      expect(page).to have_current_path(proposal_path(proposal))
      expect(user.reload.plz.to_s).to eq "80331"

      find("div.supports [type='submit']", match: :first).click

      expect(page).to have_css("div.supports.-voted")
      expect(page).to have_no_css("div.participation-not-allowed", visible: :all)
    end
  end
end

require "rails_helper"

describe "Consent banner", type: :system do
  let(:banner) { ".klaro .cookie-notice:not(.cookie-notice-hidden)" }

  before { page.driver.browser.manage.delete_cookie("klaro") }

  def visit_home
    visit root_path(locale: :de)
  end

  def stored_consent
    JSON.parse(CGI.unescape(page.driver.browser.manage.cookie_named("klaro")[:value]))
  end

  context "with Google Übersetzer active" do
    before { set_setting("extended_feature.general.enable_google_translate", true) }

    it "offers Alle ablehnen next to Alle akzeptieren" do
      visit_home

      within(banner) do
        expect(page).to have_button("Alle ablehnen")
        expect(page).to have_button("Alle akzeptieren")
      end
    end

    it "names the translator and offers settings, privacy policy and imprint below the buttons" do
      imprint = SiteCustomization::Page.find_by!(footer_key: "impressum")
      imprint.update!(status: "published")

      visit_home

      within(banner) do
        expect(page).to have_css("h2", text: "Cookies und externe Dienste")
        expect(page).to have_css("strong", text: "Google Übersetzer")

        within(".dt-cookie-links") do
          expect(page).to have_button("Einstellungen")
          expect(page).to have_link("Datenschutzerklärung", href: "/privacy")
          expect(page).to have_link(imprint.title, href: page_path(imprint.slug))
        end

        expect(page).not_to have_css(".dt-cookie-switch")
      end
    end

    it "opens the settings with one row per service and saves the choice" do
      visit_home
      within(banner) { click_button "Einstellungen" }

      within(".klaro .cookie-modal") do
        expect(page).to have_css("h1", text: "Cookie-Einstellungen")
        expect(page).to have_content("Notwendige Cookies")
        expect(page).to have_content("immer aktiv")
        expect(page).not_to have_content("Session cookie")
        expect(page).not_to have_content("Realisiert mit Klaro")
        expect(page).to have_button("Alle ablehnen")
        expect(page).to have_button("Alle akzeptieren")

        find("label[for='service-item-google_translate_accepted']").click
        click_button "Auswahl speichern"
      end

      expect(page).not_to have_css(".klaro .cookie-modal")
      expect(stored_consent["google_translate_accepted"]).to be true
    end

    it "keeps the translator off after Alle ablehnen and does not show the banner again" do
      visit_home
      within(banner) { click_button "Alle ablehnen" }

      visit_home

      expect(page).not_to have_css(banner)
      expect(stored_consent["google_translate_accepted"]).to be false
      expect(page).not_to have_css("#google_translate_element_desktop")
    end
  end

  context "without an optional service" do
    it "shows a notice with OK only and does not show it again after OK" do
      visit_home

      within(banner) do
        expect(page).to have_button("OK")
        expect(page).not_to have_button("Alle akzeptieren")
        expect(page).not_to have_button("Alle ablehnen")
        click_button "OK"
      end

      visit_home

      expect(page).not_to have_css(banner)
    end
  end

  # On a phone the bar at the bottom carries the button of the page; the notice stands above it
  # so the button stays in reach (Tobias' overview pages, 05.12.2026).
  describe "on a phone" do
    include_context "with every process switched on"

    # The next example gets the window back in its size, or it runs at the width of a phone.
    before { @window_size = Capybara.current_window.size }
    after { Capybara.current_window.resize_to(*@window_size) }

    it "stands above the bar at the bottom that carries the button of the page" do
      Capybara.current_window.resize_to(390, 800)

      visit ideas_path(locale: :de)

      expect(page).to have_css(banner)
      expect(page).to have_css(".list-toolbar--action.mobile-fixed-on-bottom-action a")

      notice_bottom = page.evaluate_script("document.querySelector('#{banner}').getBoundingClientRect().bottom")
      bar_top = page.evaluate_script(
        "document.querySelector('.mobile-fixed-on-bottom-action').getBoundingClientRect().top"
      )

      expect(notice_bottom).to be <= bar_top
    end
  end

  it "links to the privacy policy and keeps the footer links reachable" do
    imprint = SiteCustomization::Page.find_by!(footer_key: "impressum")
    imprint.update!(status: "published")

    visit_home

    within(banner) { expect(page).to have_link("Datenschutzerklärung", href: "/privacy") }

    within(".subfooter-legal") { click_link imprint.title }

    expect(page).to have_current_path(page_path(imprint.slug))
  end
end

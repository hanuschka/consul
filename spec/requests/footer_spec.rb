require "rails_helper"

describe "Footer", type: :request do
  let(:page) { Capybara.string(response.body) }

  # Sprockets compiles the layout's stylesheets on a concurrent-ruby worker thread, where libsass
  # blows the smaller stack and raises "Internal Error: Not enough space".
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    %w[twitter facebook youtube telegram instagram].each { |network| set_setting("#{network}_handle", "") }
  end

  def fill_footer_block(key, body)
    create(:site_customization_content_block,
           name: "custom", key: key, locale: SiteCustomization::ContentBlock.canonical_locale, body: body)
  end

  describe "the closing strip" do
    it "marks the legal links as one navigation and lists the published footer pages" do
      imprint = SiteCustomization::Page.find_by!(footer_key: "impressum")
      imprint.update!(status: "published")

      get root_path

      expect(page).to have_css("footer nav.subfooter-legal[aria-label='#{I18n.t("custom.layouts.footer.navigation_heading")}']",
                               count: 1)
      expect(page).to have_css("nav.subfooter-legal a[href='#{page_path(imprint.slug)}']", text: imprint.title)
      expect(page).not_to have_css("footer h2.show-for-sr")
    end

    it "leaves out a footer page that is not published" do
      imprint = SiteCustomization::Page.find_by!(footer_key: "impressum")
      imprint.update!(status: "draft")

      get root_path

      expect(page).not_to have_css("nav.subfooter-legal a[href='#{page_path(imprint.slug)}']")
    end

    it "keeps the cookie settings and says that the API docs open in a new tab" do
      get root_path

      expect(page).to have_css("nav.subfooter-legal a[onclick='klaro.show();return false;']",
                               text: I18n.t("custom.layouts.footer.statistic_cookies_settings"))
      expect(page).to have_css("nav.subfooter-legal a[href='#{api_docs_path}'][target='_blank'][rel='noopener'] " \
                               ".show-for-sr", text: I18n.t("shared.target_blank").strip)
    end

    it "carries the year and the note on CONSUL as one small line, not as a column" do
      get root_path

      expect(page).to have_css(".subfooter .subfooter-credit .subfooter-copyright",
                               text: I18n.t("layouts.footer.copyright", year: Time.current.year))
      expect(page).to have_css(".subfooter-credit .subfooter-description a[href='#{I18n.t("layouts.footer.consul_url")}']")
      expect(page).to have_css(".subfooter-credit .subfooter-description " \
                               "a[href='#{I18n.t("custom.layouts.footer.demokratie_url")}']")
      expect(page).not_to have_css("footer .footer-brand")
      expect(page).not_to have_css("footer .footer-main .footer-description")
    end

    it "offers the guest sign-in only when the platform allows guests" do
      get root_path

      expect(page).not_to have_css("nav.subfooter-legal a[href='#{new_guest_user_registration_path}']")

      set_setting("extended_feature.general.show_guest_login_links", "active")
      get root_path

      expect(Capybara.string(response.body))
        .to have_css("nav.subfooter-legal a[href='#{new_guest_user_registration_path}']")
    end
  end

  describe "the columns" do
    it "are left out when the platform has neither a content block nor a contact" do
      get root_path

      expect(page).not_to have_css("footer .footer-main")
      expect(page).to have_css("footer .subfooter")
    end

    it "show a filled content block to every visitor, without the hint for administrators" do
      fill_footer_block("footer_block_1", "<p>Rathaus, Marktplatz 1</p>")

      get root_path

      expect(page).to have_css("footer .footer-main .footer-column", count: 1)
      expect(page).to have_css("footer .footer-column .footer-content-block", text: "Rathaus, Marktplatz 1")
      expect(page).not_to have_css("footer .footer-content-block--admin-empty-hint")
    end

    it "show the social networks with their name and the note on the new tab" do
      set_setting("facebook_handle", "stadt.beispiel")

      get root_path

      expect(page).to have_css("footer .footer-contact h2.footer-heading", text: I18n.t("custom.layouts.footer.contact.title"))
      expect(page).to have_css("footer .footer-social-list li", count: 1)
      expect(page).to have_css(
        "footer .footer-social-list a[href='https://www.facebook.com/stadt.beispiel/'][target='_blank'][rel='noopener'] " \
        ".show-for-sr",
        text: I18n.t("shared.target_blank").strip
      )
      expect(page).to have_css("footer .footer-social-list a .icon-facebook[aria-hidden='true']")
    end

    it "show both content blocks with the empty hint to an administrator" do
      login_as(create(:administrator).user)

      get root_path

      expect(page).to have_css("footer .footer-content-block.js-toggle-empty-hint-on-content.is-content-empty", count: 2)
      expect(page).to have_css("footer .footer-content-block--admin-empty-hint[role='note']", count: 2)
    end
  end
end

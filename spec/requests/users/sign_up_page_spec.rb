require "rails_helper"

describe "Registration and guest pages", type: :request do
  let(:page) { Capybara.string(response.body) }

  describe "registration" do
    before { get new_user_registration_path }

    it "has one main heading and the line under it" do
      expect(page).to have_css("h1", count: 1)
      expect(page).to have_css(".auth-page-template--body h1", text: I18n.t("devise_views.users.registrations.new.title"))
      expect(page).to have_css("p.auth-page-template--hint",
                               text: I18n.t("custom.devise_views.users.registrations.new.message"))
    end

    it "shows the password hint between the label and the field" do
      expect(page).to have_css("label.auth-page-template--field-label[for='user_password'] + " \
                               "#user_password-help-text + #user_password[aria-describedby='user_password-help-text']")
    end

    it "closes with the wide button in the colour of the municipality" do
      button = page.find("input[type='submit']")

      expect(button[:value]).to eq I18n.t("custom.devise_views.users.registrations.new.submit")
      expect(button[:class].split).to match_array %w[button expanded]
    end

    it "names a group a municipality asks about as the legend of its boxes" do
      group = create(:individual_group, kind: "soft", visible: true, name: "Wohnviertel")
      value = create(:individual_group_value, individual_group: group, name: "Altstadt")

      get new_user_registration_path

      expect(page).to have_css("fieldset.auth-page-template--options > legend", text: "Wohnviertel")
      expect(page).to have_css("fieldset.auth-page-template--options label.checkbox-label input[type='checkbox'][value='#{value.id}']")
      expect(page).to have_css("fieldset.auth-page-template--options label.checkbox-label", text: "Altstadt")
    end

    it "keeps the consents, the trap for robots and the way to the sign-in page" do
      %w[terms_data_storage terms_data_protection terms_general newsletter].each do |name|
        expect(page).to have_css("label.checkbox-label--aligned[for='user_#{name}'] input[type='checkbox']")
      end
      expect(page).to have_css("input#user_address[tabindex='-1']")
      expect(page).to have_content(I18n.t("custom.terms.revoke_consent.text"))
      expect(page).to have_link(I18n.t("devise_views.shared.links.login"), href: new_user_session_path)
    end
  end

  describe "guest" do
    before { get new_guest_user_registration_path }

    it "has one main heading and names the field above it" do
      title = I18n.t("custom.devise_views.users.registrations.sign_in_guest.title")

      expect(page).to have_css("h1", count: 1)
      expect(page).to have_css(".auth-page-template--body h1", text: title)
      expect(page).to have_css("label.auth-page-template--field-label[for='user_username']",
                               text: I18n.t("custom.devise_views.users.registrations.sign_in_guest.username_placeholder"))
      expect(page).to have_css("#user_username:not([placeholder])")
      expect(page).to have_content(I18n.t("custom.devise_views.users.registrations.sign_in_guest.username_hint"))
    end

    it "closes with the wide button and keeps the two consents and the trap for robots" do
      button = page.find("input[type='submit']")

      expect(button[:value]).to eq I18n.t("custom.devise_views.users.registrations.sign_in_guest.submit")
      expect(button[:class].split).to match_array %w[button expanded]
      expect(page).to have_css("label.checkbox-label--aligned input[type='checkbox']", count: 2)
      expect(page).to have_css("input#user_address[tabindex='-1']")
    end
  end

  describe "other services" do
    before { Setting["feature.twitter_login"] = true }

    it "stand above the registration form, the divider under them" do
      get new_user_registration_path

      expect(page).to have_css(".auth-page-template--body > .auth-page-template--oauth.-first + form")
      expect(page).to have_css(".oauth-logins--grid + .oauth-logins--divider")
      expect(page).to have_css(".oauth-logins--grid a.button-twitter")
    end

    it "stay under the form on the sign-in page, the divider above them" do
      get new_user_session_path

      expect(page).to have_css("form ~ .auth-page-template--oauth .oauth-logins")
      expect(page).to have_css(".oauth-logins > .oauth-logins--divider:first-child")
      expect(page).not_to have_css(".auth-page-template--oauth.-first")
    end
  end

  describe "long registration form" do
    before do
      Setting["extra_fields.registration.extended"] = "active"
      Setting["extra_fields.registration.check_documents"] = "active"
      get new_user_registration_path
    end

    it "has a section with a heading for access, person, address, document and consents" do
      headings = page.all(".auth-page-template--section > h2").map(&:text)

      expect(headings).to eq(%w[access person address document consents].map do |key|
        I18n.t("custom.devise_views.users.registrations.new.sections.#{key}")
      end)
      expect(page).to have_css("h1", count: 1)
    end

    it "asks for the password together with name and email" do
      access = page.first(".auth-page-template--section")

      %w[user_username user_email user_password user_password_confirmation].each do |id|
        expect(access).to have_css("##{id}")
      end
    end

    it "asks for the date of birth as day, month and year, each with a name" do
      selects = page.all("fieldset.user-date-of-birth select").map { |select| select[:id] }

      expect(selects).to eq %w[user_date_of_birth_3i user_date_of_birth_2i user_date_of_birth_1i]
      { "3i" => :day, "2i" => :month, "1i" => :year }.each do |part, word|
        name = I18n.t("custom.devise_views.users.registrations.new.birth.#{word}")
        expect(page).to have_css("label.show-for-sr[for='user_date_of_birth_#{part}']", text: name)
        expect(page).to have_css("#user_date_of_birth_#{part} option[value='']", text: name)
      end
    end

    it "asks for the address in the order it is written" do
      fields = page.all("#user-regular-address-fields input").map { |input| input[:id] }

      expect(fields).to eq %w[user_street_name user_street_number user_street_number_extension user_plz user_city_name]
    end

    it "describes the two pictures of the documents" do
      expect(page).to have_css(".auth-page-template--documents img[alt='#{I18n.t("custom.users.card_label")}']")
      expect(page).to have_css(".auth-page-template--documents img[alt='#{I18n.t("custom.users.pass_label")}']")
    end
  end
end

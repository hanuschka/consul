require "rails_helper"

describe "Account pages behind the sign-in", type: :request do
  let(:page) { Capybara.string(response.body) }
  let(:user) { create(:user) }

  before { login_as(user) }

  describe "email and password" do
    before { get edit_user_registration_path }

    it "has a page title and one main heading after the back link" do
      title = I18n.t("devise_views.users.registrations.edit.edit")

      expect(page).to have_title(/\A#{title} \|/)
      expect(page).to have_css(".auth-page-template--body > a.back + h1", text: title)
      expect(page).to have_css("h1", count: 1)
    end

    it "names every field above it, without placeholders" do
      %w[email current_password password password_confirmation].each do |field|
        expect(page).to have_css("label.auth-page-template--field-label[for='user_#{field}']")
        expect(page).to have_css("#user_#{field}:not([placeholder])")
      end
    end

    it "explains the new password in its hint, read out with the field" do
      expect(page).to have_css("#user_password-help-text",
                               text: I18n.t("devise_views.passwords.edit.password_hint"))
      expect(page).to have_css("#user_password[aria-describedby='user_password-help-text'][autocomplete='new-password']")
      expect(page).to have_css("#user_current_password[autocomplete='current-password']")
    end

    it "closes with the wide button" do
      expect(page.find("input[type='submit']")[:class].split).to match_array %w[button expanded]
    end
  end

  describe "deleting the account" do
    before { get users_registrations_delete_form_path }

    it "has a page title, one main heading and the warning" do
      title = I18n.t("devise_views.users.registrations.delete_form.title")

      expect(page).to have_title(/\A#{title} \|/)
      expect(page).to have_css(".auth-page-template--body > a.back + h1", text: title)
      expect(page).to have_css(".dt-notice.-warning", text: I18n.t("devise_views.users.registrations.delete_form.info"))
    end

    it "names the field for the reason and says it is optional" do
      expect(page).to have_css("label.auth-page-template--field-label[for='user_erase_reason']",
                               text: I18n.t("devise_views.users.registrations.delete_form.erase_reason_label"))
      expect(page).to have_css("#user_erase_reason-help-text",
                               text: I18n.t("devise_views.users.registrations.delete_form.info_reason"))
    end
  end

  describe "data comparison" do
    before do
      Setting["extra_fields.verification.check_documents"] = "active"
      get new_residence_path
    end

    it "has a page title and sections for person, address, document and consents" do
      title = I18n.t("verification.residence.new.title")

      expect(page).to have_title(/\A#{Regexp.escape(title)} \|/)
      expect(page).to have_css("h1", text: title, count: 1)
      expect(page.all(".auth-page-template--section > h2").map(&:text)).to eq(
        %w[person address document consents].map do |key|
          I18n.t("custom.devise_views.users.registrations.new.sections.#{key}")
        end
      )
    end

    it "names first and last name, gender and document above the field" do
      %w[first_name last_name gender document_type document_last_digits].each do |field|
        expect(page).to have_css("label.auth-page-template--field-label[for='residence_#{field}']")
        expect(page).to have_css("#residence_#{field}:not([placeholder])")
      end
    end

    it "asks for the date of birth as day, month and year, each with a name" do
      selects = page.all("fieldset.user-date-of-birth select").map { |select| select[:id] }

      expect(selects).to eq %w[residence_date_of_birth_3i residence_date_of_birth_2i residence_date_of_birth_1i]
      %w[3i 2i 1i].each do |part|
        expect(page).to have_css("label.show-for-sr[for='residence_date_of_birth_#{part}']")
      end
    end

    it "describes the two pictures of the documents and closes with the wide button" do
      expect(page).to have_css(".auth-page-template--documents img[alt='#{I18n.t("custom.users.card_label")}']")
      expect(page).to have_css(".auth-page-template--documents img[alt='#{I18n.t("custom.users.pass_label")}']")
      expect(page.find("#new_residence_submit")[:class].split).to match_array %w[button expanded]
    end
  end

  describe "completing the data of the account" do
    before do
      Setting["extra_fields.registration.extended"] = "active"
      Setting["extra_fields.registration.check_documents"] = "active"
      get edit_details_account_path
    end

    it "has a page title, one main heading after the back link and sections" do
      title = I18n.t("custom.account.edit_details.title")

      expect(page).to have_title(/\A#{title} \|/)
      expect(page).to have_css(".auth-page-template--body > a.back + h1", text: title)
      expect(page).to have_css("h1", count: 1)
      expect(page.all(".auth-page-template--section > h2").map(&:text)).to eq(
        %w[access person address].map do |key|
          I18n.t("custom.devise_views.users.registrations.new.sections.#{key}")
        end + [I18n.t("custom.account.edit_details.documents_label")]
      )
    end

    it "names every field above it, without placeholders" do
      %w[username gender first_name last_name document_type document_last_digits].each do |field|
        expect(page).to have_css("label.auth-page-template--field-label[for='user_#{field}']")
        expect(page).to have_css("#user_#{field}:not([placeholder])")
      end
    end

    it "asks for the date of birth as day, month and year, each with a name" do
      selects = page.all("fieldset.user-date-of-birth select").map { |select| select[:id] }

      expect(selects).to eq %w[user_date_of_birth_3i user_date_of_birth_2i user_date_of_birth_1i]
      %w[3i 2i 1i].each do |part|
        expect(page).to have_css("label.show-for-sr[for='user_date_of_birth_#{part}']")
      end
    end

    it "describes the pictures of the documents and closes with the wide button" do
      expect(page).to have_css(".auth-page-template--documents img[alt='#{I18n.t("custom.users.card_label")}']")
      expect(page.find("input[type='submit']")[:class].split).to match_array %w[button expanded]
    end

    it "shows a rejected change again in the frame, with the error at its field" do
      patch update_details_account_path, params: { user: { username: "" } }

      expect(page).to have_css(".auth-page-template--body > a.back + h1",
                               text: I18n.t("custom.account.edit_details.title"))
      expect(page).to have_css("#user_username.is-invalid-input + small.form-error")
    end
  end
end

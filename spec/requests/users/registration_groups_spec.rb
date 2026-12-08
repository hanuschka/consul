require "rails_helper"

describe "Individual groups at registration", type: :request do
  let(:email) { "gruppe@siegburg.de" }

  let(:registration_params) do
    {
      user: {
        username: "Gruppentest",
        email: email,
        password: "Aa12345678!",
        password_confirmation: "Aa12345678!",
        terms_data_storage: "1",
        terms_data_protection: "1",
        terms_general: "1"
      }
    }
  end

  before do
    set_setting("extra_fields.registration.extended", nil)
    set_setting("extra_fields.registration.check_documents", nil)
  end

  around do |example|
    InvisibleCaptcha.timestamp_enabled = false
    example.run
    InvisibleCaptcha.timestamp_enabled = true
  end

  def register(overrides = {})
    post user_registration_path, params: registration_params.deep_merge(user: overrides)
  end

  def registered_user
    User.find_by(email: email)
  end

  describe "optional groups chosen by the user" do
    let(:schueler) { create(:individual_group, name: "Schüler*innen", kind: "soft", visible: true) }
    let!(:gymnasium) { create(:individual_group_value, individual_group: schueler, name: "Gymnasium") }
    let!(:realschule) { create(:individual_group_value, individual_group: schueler, name: "Realschule") }

    before do
      allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
      allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    end

    it "shows visible optional groups on the registration form" do
      get new_user_registration_path

      expect(response.body).to include("Schüler*innen", "Gymnasium", "Realschule")
    end

    it "does not show invisible optional groups" do
      hidden = create(:individual_group, name: "Interne Gruppe", kind: "soft", visible: false)
      create(:individual_group_value, individual_group: hidden, name: "Intern")

      get new_user_registration_path

      expect(response.body).not_to include("Interne Gruppe")
    end

    it "assigns every value the user ticked" do
      register(individual_group_value_ids: [gymnasium.id, realschule.id])

      expect(registered_user.individual_group_values).to contain_exactly(gymnasium, realschule)
    end
  end

  describe "automatic assignment" do
    let(:verwaltung) { create(:individual_group, name: "Verwaltung", kind: "hard") }

    it "assigns a value whose email pattern matches the end of the address" do
      value = create(:individual_group_value, individual_group: verwaltung, email_pattern: "@siegburg.de")

      register

      expect(registered_user.individual_group_values).to include(value)
    end

    it "does not assign a value whose pattern only matches a subdomain" do
      value = create(:individual_group_value, individual_group: verwaltung, email_pattern: "@siegburg.de")

      register(email: "gruppe@sub.siegburg.de")

      expect(User.find_by(email: "gruppe@sub.siegburg.de").individual_group_values).not_to include(value)
    end

    it "assigns right at registration, before the email is confirmed" do
      value = create(:individual_group_value, individual_group: verwaltung, email_pattern: "@siegburg.de")

      register

      expect(registered_user).not_to be_confirmed
      expect(registered_user.individual_group_values).to include(value)
    end
  end
end

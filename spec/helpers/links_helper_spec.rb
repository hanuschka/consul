require "rails_helper"

describe LinksHelper do
  describe "#link_to_signin" do
    let(:phase) { create(:proposal_phase) }

    it "marks the link for the sign-in window in the new design" do
      link = helper.link_to_signin(intended_path: "/proposals/new", class: "probe")

      expect(link).to include('class="probe js-auth-window"')
      expect(link).to include(%(href="#{new_user_session_path(intended_path: "/proposals/new")}"))
    end

    it "passes the phase on, so the window can offer what the phase allows" do
      link = helper.link_to_signin(projekt_phase: phase)

      expect(link).to include(%(href="#{new_user_session_path(projekt_phase_id: phase.id)}"))
      expect(link).not_to include("projekt_phase=")
    end

    it "leaves the link as it is in the old design" do
      allow(Setting).to receive(:new_design_enabled?).and_return(false)

      link = helper.link_to_signin(intended_path: "/proposals/new", projekt_phase: phase, class: "probe")

      expect(link).to include('class="probe"')
      expect(link).to include(%(href="#{new_user_session_path(intended_path: "/proposals/new")}"))
    end

    it "does not change the options of the caller" do
      options = { intended_path: "/proposals/new", class: "probe" }

      helper.link_to_signin(options)

      expect(options).to eq(intended_path: "/proposals/new", class: "probe")
    end
  end

  describe "#link_to_guest_signin" do
    it "makes the visitor a guest with one click, without the window, in the new design" do
      link = helper.link_to_guest_signin(intended_path: "/proposals/new")

      expect(link).not_to include("js-auth-window")
      expect(link).to include('rel="nofollow"')
      expect(link).to include(%(href="#{new_guest_user_registration_path(intended_path: "/proposals/new")}"))
    end

    it "leaves the link as it is in the old design" do
      allow(Setting).to receive(:new_design_enabled?).and_return(false)

      link = helper.link_to_guest_signin(intended_path: "/proposals/new")

      expect(link).not_to include("js-auth-window")
      expect(link).to include(%(href="#{new_guest_user_registration_path(intended_path: "/proposals/new")}"))
    end
  end

  describe "#link_to_enter_missing_user_data" do
    let(:phase) { create(:proposal_phase, geozone_restricted: "only_citizens") }
    let(:user) { create(:user) }
    let(:window_link) { %(href="#{missing_data_account_path(projekt_phase_id: phase.id)}") }
    let(:page_link) { %(href="#{verification_path}") }

    before { allow(helper).to receive(:current_user).and_return(user) }

    it "opens the form in the window where the account may fill in what the phase asks for" do
      link = helper.link_to_enter_missing_user_data(projekt_phase: phase)

      expect(link).to include('class="js-auth-window"')
      expect(link).to include(window_link)
      expect(link).to include(I18n.t("custom.shared.enter_missing_user_data"))
    end

    it "leads to the verification without a phase" do
      link = helper.link_to_enter_missing_user_data

      expect(link).to include(page_link)
      expect(link).not_to include("js-auth-window")
    end

    it "leads to the verification where the account has nothing to fill in itself" do
      user.update_columns(verified_at: Time.current)

      link = helper.link_to_enter_missing_user_data(projekt_phase: phase)

      expect(link).to include(page_link)
      expect(link).not_to include("js-auth-window")
    end

    it "leads to the verification for a guest and for a visitor without a session" do
      [build(:user, guest: true), nil].each do |visitor|
        allow(helper).to receive(:current_user).and_return(visitor)

        link = helper.link_to_enter_missing_user_data(projekt_phase: phase)

        expect(link).to include(page_link)
        expect(link).not_to include("js-auth-window")
      end
    end

    it "leads to the verification in the old design" do
      allow(Setting).to receive(:new_design_enabled?).and_return(false)

      link = helper.link_to_enter_missing_user_data(projekt_phase: phase)

      expect(link).to include(page_link)
      expect(link).not_to include("js-auth-window")
    end
  end

  describe "#link_to_sms_signin" do
    let(:phase) { create(:proposal_phase, user_status: "registered") }

    def enable_sms_login(projekt_phase)
      ProjektPhaseSetting.find_or_initialize_by(projekt_phase: projekt_phase, key: "feature.general.sms_login")
                         .update!(value: "active")
    end

    it "returns nothing without a phase" do
      expect(helper.link_to_sms_signin).to be_nil
    end

    it "returns nothing while the phase has SMS sign-in off" do
      expect(helper.link_to_sms_signin(projekt_phase: phase)).to be_nil
    end

    it "links to the SMS sign-in page with the phase while the phase has SMS sign-in on" do
      enable_sms_login(phase)

      link = helper.link_to_sms_signin(projekt_phase: phase)

      expect(link).to include(%(href="#{new_sms_sign_in_path(projekt_phase_id: phase.id)}"))
    end

    it "passes the intended path on" do
      enable_sms_login(phase)

      link = helper.link_to_sms_signin(projekt_phase: phase, intended_path: "/proposals/new", class: "probe")

      expect(link).to include(ERB::Util.html_escape(new_sms_sign_in_path(intended_path: "/proposals/new",
                                                                         projekt_phase_id: phase.id)))
      expect(link).to include('class="probe js-sms-sign-in"')
    end

    it "returns nothing for a phase that requires verified users" do
      phase.update!(user_status: "verified")
      enable_sms_login(phase)

      expect(helper.link_to_sms_signin(projekt_phase: phase)).to be_nil
    end
  end
end

require "rails_helper"

describe LinksHelper do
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

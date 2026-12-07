require "rails_helper"

describe Proposals::NewVotesComponent, type: :component do
  let(:proposal) { create(:proposal) }

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(nil)
    allow_any_instance_of(Proposals::NewVotesComponent).to receive(:projekt_phase_feature?).and_return(true)
    allow_any_instance_of(ProjektPhase).to receive(:permission_problem).and_return(:not_logged_in)
  end

  it "offers SMS sign-in to signed-out visitors while the phase has SMS sign-in on" do
    ProjektPhaseSetting.find_or_initialize_by(projekt_phase: proposal.projekt_phase, key: "feature.general.sms_login")
                       .update!(value: "active")

    render_inline(Proposals::NewVotesComponent.new(proposal.reload))

    expect(page).to have_link(I18n.t("sms_sign_in.hint.link"),
                              href: "/users/sms_sign_in?projekt_phase_id=#{proposal.projekt_phase.id}")
  end

  it "does not offer SMS sign-in while the phase has SMS sign-in off" do
    render_inline(Proposals::NewVotesComponent.new(proposal))

    expect(page).not_to have_link(I18n.t("sms_sign_in.hint.link"))
  end
end

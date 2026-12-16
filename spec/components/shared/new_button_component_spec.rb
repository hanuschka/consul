require "rails_helper"

describe Shared::NewButtonComponent, type: :component do
  let(:proposal_phase) { create(:proposal_phase) }

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(nil)
    allow_any_instance_of(ProjektPhase).to receive(:permission_problem).and_return(:not_logged_in)
  end

  def render_button
    render_inline(Shared::NewButtonComponent.new(projekt_phase: proposal_phase))
  end

  it "keeps the hint for signed-out visitors hidden behind the button, with the ways to sign in" do
    render_button

    expect(page).to have_css("a.new-resource-button")
    hint = page.find("a.new-resource-button + .new-resource-not-allowed-message", visible: :all)
    expect(hint[:style]).to include("display:none")
    expect(hint).to have_css("a[href^='/users/sign_in?intended_path=']", visible: :all)
    expect(hint).to have_css("a[href^='/users/sign_up?intended_path=']", visible: :all)
  end

  it "marks the sign-in link of the hint for the sign-in window and tells it the phase" do
    render_button

    link = page.find(".new-resource-not-allowed-message a.js-auth-window[href^='/users/sign_in?']",
                     visible: :all)
    expect(link[:href]).to include("intended_path=")
    expect(link[:href]).to include("projekt_phase_id=#{proposal_phase.id}")
  end

  it "shows the hint as the soft note in the new design, not as a red box" do
    render_button

    expect(page).to have_css(".new-resource-not-allowed-message[tabindex='-1']", visible: :all)
    expect(page).not_to have_css(".new-resource-not-allowed-message.callout", visible: :all)
    expect(page).not_to have_css(".callout.alert", visible: :all)
  end

  it "keeps the red box in the old design" do
    allow(Setting).to receive(:new_design_enabled?).and_return(false)

    render_button

    expect(page).to have_css(".callout.alert.new-resource-not-allowed-message[tabindex='-1']", visible: :all)
  end

  {
    "an administrator" => ->(_projekt) { create(:administrator).user },
    "a manager of the projekt" => ->(projekt) {
      create(:projekt_manager_assignment, :manage, projekt: projekt).projekt_manager.user
    }
  }.each do |staff, staff_user|
    it "keeps the button of #{staff} in an ended phase, the user view gets the note of a citizen" do
      user = instance_exec(proposal_phase.projekt, &staff_user)
      allow(vc_test_controller).to receive(:current_user).and_return(user)
      allow_any_instance_of(ProjektPhase).to receive(:permission_problem).and_return(nil)
      proposal_phase.update!(active: true, start_date: 1.week.ago, end_date: 1.day.ago)

      render_button

      note = page.find(".new-resource-not-allowed-message.js-studio-show-on-preview", visible: :all)
      expect(note.text(:all)).to include(
        I18n.t("custom.projekt_phases.permission_problem.new_button_component.shared.phase_expired")
      )
    end
  end

  it "renders no hint for a visitor who may create an entry" do
    allow_any_instance_of(ProjektPhase).to receive(:permission_problem).and_return(nil)

    render_button

    expect(page).to have_css("a.new-resource-button")
    expect(page).not_to have_css(".new-resource-not-allowed-message", visible: :all)
  end
end

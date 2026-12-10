require "rails_helper"

describe Projekts::IframeGateComponent, type: :component do
  let(:phase) do
    ProjektPhase.find(create(:projekt_phase, type: "ProjektPhase::IframePhase", active: true,
                                             start_date: 1.day.ago, end_date: 1.day.from_now).id)
  end
  let(:back) { CGI.escape("/#{phase.projekt.page.slug}?projekt_phase_id=#{phase.id}") }

  it "asks a visitor to sign in to see the content and leads back to the phase" do
    render_inline(described_class.new(phase, :not_logged_in))

    expect(page).to have_css(".list-empty--title", exact_text: I18n.t("custom.formular_answer.gate.login.title"))
    expect(page).to have_css(".list-empty--text", exact_text: I18n.t("custom.projekt_phases.iframe_gate.login_text"))
    expect(page).to have_link(I18n.t("custom.formular_answer.gate.login.sign_in"),
                              href: "/users/sign_in?intended_path=#{CGI.escape(back)}")
    expect(page).to have_link(I18n.t("custom.formular_answer.gate.login.sign_up"))
  end

  it "puts a title about the content in front of any other reason" do
    render_inline(described_class.new(phase, :only_admins))

    expect(page).to have_css(".list-empty--title", exact_text: I18n.t("custom.projekt_phases.iframe_gate.other_title"))
    expect(page).to have_css(".list-empty--text")
    expect(page).to have_no_link(I18n.t("custom.formular_answer.gate.login.sign_in"))
  end

  it "takes the sentence of an ended phase as the title" do
    render_inline(described_class.new(phase, :phase_expired))

    expect(page).to have_css(".list-empty--title", exact_text: I18n.t(
      "custom.projekt_phases.permission_problem.new_button_component.shared.phase_expired"
    ))
  end
end

require "rails_helper"

describe Pages::Projekts::SidebarCtaComponent, type: :component do
  let(:projekt_phase) { create(:proposal_phase, active: true) }
  let(:card_title) { I18n.t("custom.projekt_phases.cta.title") }

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(create(:user))
  end

  it "is not rendered when only admins may create in the phase" do
    allow(projekt_phase).to receive(:selectable_by_admins_only?).and_return(true)

    render_inline(described_class.new(projekt_phase))

    expect(page).not_to have_content(card_title)
  end

  it "is rendered when citizens may create in the phase" do
    allow(projekt_phase).to receive(:selectable_by_admins_only?).and_return(false)

    render_inline(described_class.new(projekt_phase))

    expect(page).to have_content(card_title)
  end
end

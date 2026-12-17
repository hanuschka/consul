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

  describe "a phase with places" do
    let(:phase) { create(:point_of_interest_phase, active: true) }
    let(:button_text) { I18n.t("custom.projekt_point_of_interest_pins.index.add_pin") }

    it "carries the button that creates a place, like the other phases with a create button" do
      render_inline(Pages::Projekts::SidebarCtaComponent.new(phase))

      expect(page).to have_link(button_text, class: "new-resource-button")
    end

    it "has no button where citizens may not set places" do
      phase.settings.find_by!(key: "feature.general.users_can_create_pins").update!(value: "")
      phase.reload

      render_inline(Pages::Projekts::SidebarCtaComponent.new(phase))

      expect(page).not_to have_link(button_text)
      expect(page).not_to have_content(card_title)
    end
  end

  describe "a phase that invites with a link" do
    %i[formular_phase comment_phase].each do |kind|
      it "invites to take part while the #{kind} runs" do
        phase = create(kind, active: true, start_date: 1.week.ago, end_date: 1.week.from_now)

        render_inline(Pages::Projekts::SidebarCtaComponent.new(phase))

        expect(page).to have_link(I18n.t("custom.projekt_phases.cta.#{kind}"))
      end

      it "no longer invites to take part once the #{kind} is over" do
        phase = create(kind, active: true, start_date: 2.weeks.ago, end_date: 1.week.ago)

        render_inline(Pages::Projekts::SidebarCtaComponent.new(phase))

        expect(page).not_to have_link(I18n.t("custom.projekt_phases.cta.#{kind}"))
        expect(page).not_to have_content(card_title)
      end
    end
  end
end

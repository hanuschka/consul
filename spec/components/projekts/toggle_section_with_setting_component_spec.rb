require "rails_helper"

describe Projekts::ToggleSectionWithSettingComponent, type: :component do
  let(:projekt) { create(:projekt) }
  let(:setting_key) { projekt.projekt_settings.first.key }

  def render_toggle(active)
    render_inline(described_class.new(setting_key: setting_key, projekt: projekt, enable: true, setting_active: active)) { "Bereich" }
  end

  it "names the eye button after what a click does" do
    render_toggle(true)

    expect(page).to have_css("button.js-sidebar-section-toggle-visibility[aria-label='#{I18n.t("custom.projekts.sidebar_section.hide")}']")
    expect(page).to have_css("button.js-sidebar-section-toggle-visibility i[aria-hidden='true']")
  end

  it "offers to show a hidden section" do
    render_toggle(false)

    expect(page).to have_css("button.js-sidebar-section-toggle-visibility[aria-label='#{I18n.t("custom.projekts.sidebar_section.show")}']")
  end
end

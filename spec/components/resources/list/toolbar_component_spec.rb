require "rails_helper"

describe Resources::List::ToolbarComponent, type: :component do
  describe "the switch between tiles and rows" do
    it "is one button with a half for each view" do
      render_inline(described_class.new)

      expect(page).to have_css("button[type='button'].js-resource-list-switch-view-button", count: 1)
      expect(page).to have_css(".js-resource-list-switch-view-button [data-view-mode='tiles'] i[aria-hidden='true']")
      expect(page).to have_css(".js-resource-list-switch-view-button [data-view-mode='list'] i[aria-hidden='true']")
    end

    it "is named after the view it leads to" do
      render_inline(described_class.new(wide: false))

      to_list = I18n.t("custom.accessibility.shared.switch-view-button.to-list")
      expect(page).to have_css(".js-resource-list-switch-view-button[aria-label='#{to_list}'][title='#{to_list}']")

      render_inline(described_class.new(wide: true))

      to_tile = I18n.t("custom.accessibility.shared.switch-view-button.to-tile")
      expect(page).to have_css(".js-resource-list-switch-view-button[aria-label='#{to_tile}'][title='#{to_tile}']")
    end

    it "carries both names, so the script can rename it after a switch" do
      render_inline(described_class.new)

      button = page.find(".js-resource-list-switch-view-button")
      expect(button["data-label-to-list"]).to eq I18n.t("custom.accessibility.shared.switch-view-button.to-list")
      expect(button["data-label-to-tile"]).to eq I18n.t("custom.accessibility.shared.switch-view-button.to-tile")
    end

    it "stays away where the list has one view only" do
      render_inline(described_class.new(hide_view_mode_button: true, text_search_enabled: true,
                                        i18n_namespace: "custom.proposals.index"))

      expect(page).not_to have_css(".js-resource-list-switch-view-button")
    end
  end
end

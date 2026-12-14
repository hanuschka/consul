require "rails_helper"

describe Admin::FieldEditComponent, type: :component do
  let(:custom_page) { create(:projekt).page }

  it "names its icon-only buttons for screen readers" do
    render_inline(described_class.new(record: custom_page, attribute: :title, kind: :string)) { "Titel" }

    expect(page).to have_css("button.js-projekt-banner-text-edit-button[aria-label='#{I18n.t("custom.studio.edit_field.edit")}']")
    expect(page).to have_css("button.-cancel[aria-label='#{I18n.t("custom.studio.edit_field.cancel")}']")
    expect(page).to have_css("button.-save[aria-label='#{I18n.t("custom.studio.edit_field.save")}']")
    expect(page).to have_no_css(".projekt-banner-edit-field--controlls i:not([aria-hidden='true'])")
  end
end

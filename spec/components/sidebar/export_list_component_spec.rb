require "rails_helper"

# The export of a list for administrators: a card of the side column like the others. The
# card itself carries the class that hides it in the user view, a wrapper around it shrank
# to the width of its title on a phone.
describe Sidebar::ExportListComponent, type: :component do
  let(:component) { described_class.new(path: "/proposals.csv") }

  it "is a card of the side column with the link to the download" do
    sign_in(create(:administrator).user)

    render_inline(component)

    expect(page).to have_css("section.sidebar-card.js-studio-hide-on-preview.-collapsed-on-mobile")
    expect(page).not_to have_css("div.js-studio-hide-on-preview")
    expect(page).to have_css(".sidebar-card--title-text", exact_text: "Export")
    expect(page).to have_link(I18n.t("custom.admin.common.download_current_selection"), href: "/proposals.csv")
  end

  it "is not shown to anybody else" do
    sign_in(create(:user))

    render_inline(component)

    expect(page).not_to have_css(".sidebar-card")
  end
end

require "rails_helper"

# Citizens see no light surface above the dark strip while the two content blocks of the footer
# are empty. The user view of the studio shows the page the same way (Tobias, 05.12.2026).
describe "The footer in the user view of the studio", type: :system do
  let(:projekt) { create(:projekt) }

  before do
    %w[twitter facebook youtube telegram instagram].each { |network| set_setting("#{network}_handle", "") }
    login_as(create(:administrator).user)
  end

  it "hides the surface of the empty content blocks and shows it again in the admin view" do
    visit page_path(projekt.page.slug)

    expect(page).to have_css("footer .footer-main", visible: :visible)

    find(".js-user-view-button").click

    expect(page).to have_css("body.-preview-mode")
    expect(page).to have_no_css("footer .footer-main", visible: :visible)
    expect(page).to have_css("footer .subfooter", visible: :visible)

    find(".js-admin-view-button").click

    expect(page).to have_css("footer .footer-main", visible: :visible)
  end

  it "keeps a filled content block in the user view" do
    create(:site_customization_content_block,
           name: "custom", key: "footer_block_1", locale: SiteCustomization::ContentBlock.canonical_locale,
           body: "<p>Rathaus, Marktplatz 1</p>")

    visit page_path(projekt.page.slug)
    find(".js-user-view-button").click

    expect(page).to have_css("body.-preview-mode")
    expect(page).to have_css("footer .footer-main", text: "Rathaus, Marktplatz 1", visible: :visible)
  end
end

require "rails_helper"

# Page numbers below the lists of the public pages (Kaminari theme "dt"): "Zurück" at the left,
# "Weiter" at the right, the numbers in between; on a phone "Seite 7 von 10". The administration
# keeps the regular templates.
describe DtPaginationHelper do
  def render_page(number, total: 10, controller_path: "proposals")
    allow(helper).to receive(:controller_path).and_return(controller_path)
    allow(helper).to receive(:url_for) { |options| options.is_a?(Hash) ? "/liste?page=#{options[:page]}" : options }

    Capybara.string(helper.paginate(Kaminari.paginate_array((1..total * 24).to_a).page(number).per(24)))
  end

  around { |example| I18n.with_locale(:de) { example.run } }
  before { allow(Setting).to receive(:new_design_enabled?).and_return(true) }

  it "names the navigation and keeps the list the page loading scripts look for" do
    page = render_page(7)

    expect(page).to have_css("nav.dt-pagination[aria-label='#{I18n.t("custom.pagination.label")}'] ul.pagination li a")
    expect(page).to have_no_css(".pagination-centered")
  end

  it "shows the first and the last page and two pages to each side of the current one" do
    page = render_page(7)

    numbers = page.all("li.dt-pagination--page").map { |li| li.text.squish }
    expect(numbers).to eq ["Seite 1", "Seite 5", "Seite 6", "Seite 7", "Seite 8", "Seite 9", "Seite 10"]
    expect(page).to have_css("li.dt-pagination--gap[aria-hidden='true']", count: 1)
    expect(page).to have_css("li.-current [aria-current='page']", text: "7")
    expect(page).to have_css("li.-prev a[rel='prev'][href='/liste?page=6']", text: "Zurück")
    expect(page).to have_css("li.-next a[rel='next'][href='/liste?page=8']", text: "Weiter")
    expect(page).to have_css("li.dt-pagination--position", text: "Seite 7 von 10")
    expect(page).to have_no_text("Erste")
    expect(page).to have_no_text("Letzte")
  end

  it "shows a single page instead of a gap" do
    page = render_page(5)

    numbers = page.all("li.dt-pagination--page").map { |li| li.text.squish.delete_prefix("Seite ").to_i }
    expect(numbers).to eq [1, 2, 3, 4, 5, 6, 7, 10]
    expect(page).to have_css("li.dt-pagination--gap", count: 1)
  end

  it "keeps the step back on the first page without a link" do
    page = render_page(1)

    expect(page).to have_css("li.-prev span[aria-disabled='true']", text: "Zurück")
    expect(page).to have_no_css("li.-prev a")
    expect(page).to have_css("li.-next a[href='/liste?page=2']")
  end

  it "keeps the step forward on the last page without a link" do
    page = render_page(10)

    expect(page).to have_css("li.-next span[aria-disabled='true']", text: "Weiter")
    expect(page).to have_no_css("li.-next a")
  end

  it "renders nothing for a list of one page" do
    expect(render_page(1, total: 1).native.text.strip).to be_empty
  end

  it "keeps the regular look in the administration" do
    page = render_page(7, controller_path: "admin/proposals")

    expect(page).to have_css(".pagination-centered ul.pagination")
    expect(page).to have_no_css("nav.dt-pagination")
    expect(page).to have_link(I18n.t("views.pagination.first"))
  end

  it "keeps the regular look in the old design" do
    allow(Setting).to receive(:new_design_enabled?).and_return(false)

    expect(render_page(7)).to have_no_css("nav.dt-pagination")
  end
end

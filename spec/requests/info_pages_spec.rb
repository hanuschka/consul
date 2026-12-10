require "rails_helper"

# A page of the administration without a project, such as the terms of use or the privacy
# notice (Pages::InfoPageComponent): the text in a card, a table of contents from its sections,
# a small print button at the top.
describe "A page of the administration without a project", type: :request do
  def page
    Capybara.string(response.body)
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  let(:privacy_text) do
    <<~HTML
      <h1>Datenschutzerklärung</h1>
      <h2>1. Allgemeine Hinweise</h2><p>Der Schutz Ihrer Daten.</p><hr>
      <h2>2. Verantwortlicher</h2><p>Die Stadt.</p><hr>
      <h2>3. Ihre Rechte</h2><p>Auskunft.</p>
      <table><caption>Speicherdauer</caption><tr><th>Daten</th><th>Dauer</th></tr><tr><td>Logs</td><td>7 Tage</td></tr></table>
    HTML
  end

  def create_page(content:, print: false, slug: "datenschutz-test")
    SiteCustomization::Page.create!(slug: slug, status: "published", title: "Datenschutzbestimmungen",
                                    content: content, print_content_flag: print)
  end

  it "shows the text in a card with one main heading and a table of contents" do
    create_page(content: privacy_text)

    get page_path("datenschutz-test")

    expect(page).to have_css("h1", count: 1)
    expect(page).to have_css("h1", text: "Datenschutzbestimmungen")

    card = page.find(".dt-info-page.-with-toc .dt-info-page--card")
    expect(card).to have_css("#page-content.custom-page-content h2", text: "Datenschutzerklärung")
    expect(card).to have_css("h2#abschnitt-allgemeine-hinweise", text: "1. Allgemeine Hinweise")
    expect(card).to have_text("Der Schutz Ihrer Daten.")

    toc = page.find("nav.dt-info-page--toc.js-info-page-toc[aria-label='#{I18n.t("custom.info_pages.toc.title")}']")
    expect(toc.all("a.js-info-page-toc-link").map { |a| [a[:href], a.text] }).to eq [
      ["#abschnitt-allgemeine-hinweise", "Allgemeine Hinweise"],
      ["#abschnitt-verantwortlicher", "Verantwortlicher"],
      ["#abschnitt-ihre-rechte", "Ihre Rechte"]
    ]
    toggle = toc.find("button.js-info-page-toc-toggle")
    expect(toggle["aria-expanded"]).to eq "false"
    expect(toggle["aria-controls"]).to eq "info-page-toc-list"
    expect(toggle).to have_text(I18n.t("custom.info_pages.toc.count", count: 3))
    expect(toc).to have_css("ol#info-page-toc-list")
  end

  it "lets a table scroll in its own frame that the keyboard reaches" do
    create_page(content: privacy_text)

    get page_path("datenschutz-test")

    frame = page.find(".dt-info-page--table[role='region'][tabindex='0']")
    expect(frame["aria-label"]).to eq "Speicherdauer"
    expect(frame).to have_css("table td", text: "7 Tage")
  end

  it "has no table of contents with fewer than three sections" do
    create_page(content: "<h2>Kontakt</h2><p>Rathaus</p><h2>Öffnungszeiten</h2><p>Mo bis Fr</p>")

    get page_path("datenschutz-test")

    expect(page).to have_css(".dt-info-page .dt-info-page--card", text: "Rathaus")
    expect(page).to have_no_css(".dt-info-page.-with-toc")
    expect(page).to have_no_css(".js-info-page-toc")
  end

  it "has a small print button at the top when the page asks for it" do
    create_page(content: privacy_text, print: true)

    get page_path("datenschutz-test")

    tools = page.find(".dt-info-page--card > .dt-info-page--tools")
    expect(tools).to have_css("button[type='button'].js-info-page-print", text: I18n.t("custom.info_pages.print"))
    expect(page).to have_no_css("#print_link")
  end

  it "has no print button when the page does not ask for it" do
    create_page(content: privacy_text, print: false)

    get page_path("datenschutz-test")

    expect(page).to have_no_css(".js-info-page-print")
  end

  it "shows the empty card instead of a lone print button when the page has no text" do
    create_page(content: "<p> </p>", print: true)

    get page_path("datenschutz-test")

    expect(page).to have_css(".dt-info-page .list-empty .list-empty--title", text: I18n.t("custom.info_pages.empty.title"))
    expect(page).to have_css(".list-empty--text", text: I18n.t("custom.info_pages.empty.text"))
    expect(page).to have_no_css(".js-info-page-print")
    expect(page).to have_no_css("#print_link")
    expect(page).to have_no_css(".dt-info-page--card")
  end

  it "keeps the form to report a barrier below the text" do
    SiteCustomization::Page.create!(slug: "accessibility_report", footer_key: "accessibility_report",
                                    status: "published", title: "Barriere melden",
                                    content: "<p>Melden Sie uns Barrieren.</p>")

    get page_path("accessibility_report")

    expect(page).to have_css(".dt-info-page--card #page-content", text: "Melden Sie uns Barrieren.")
    expect(page).to have_css(".dt-info-page--more #accessibility-report-form form")
  end
end

require "rails_helper"

describe ResourcePage::AsideComponent, type: :component do
  let(:report) { create(:deficiency_report, title: "Broken bench") }
  let(:share) { { title: report.title, url: "http://example.org/r/1", description: report.title, mobile: report.title } }

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(nil)
  end

  it "puts who brought the entry in, its support and the sharing into one card" do
    render_inline(described_class.new(resource: report, support_title: "Rate", share: share)) do |aside|
      aside.with_support { "the support area" }
    end

    expect(page).to have_css("aside.sidebar > section.dt-detail-card.dt-detail-action", count: 1)
    expect(page).to have_css(".dt-detail-action > .dt-detail-who .resource-item--author", text: report.author.name)
    expect(page).to have_css(".dt-detail-action .dt-detail-support h2.dt-sr", text: "Rate")
    expect(page).to have_css(".dt-detail-support .proposal-page--votes", text: "the support area")
    expect(page).to have_css(".dt-detail-action .dt-detail-share h2", text: I18n.t("proposals.show.share"))
  end

  it "offers no sharing where the module does not" do
    render_inline(described_class.new(resource: report))

    expect(page).not_to have_css(".dt-detail-share")
  end

  it "gives the author a row for each step they may take with the entry" do
    render_inline(described_class.new(resource: report)) do |aside|
      aside.with_own_link(url: "/edit", text: "Edit", icon: "fas fa-pen")
      aside.with_own_link(url: "/delete", text: "Delete", icon: "fas fa-trash-alt", danger: true, method: :delete)
    end

    expect(page).to have_css(".dt-detail-own h2.dt-detail-card--title", text: I18n.t("custom.shared.detail.own_entry"))
    expect(page).to have_css(".dt-detail-own ul.dt-detail-rows li", count: 2)
    expect(page).to have_css(".dt-detail-rows a.dt-detail-row:not(.-danger)[href='/edit'] i.fa-pen[aria-hidden='true']")
    expect(page).to have_css(".dt-detail-rows a.dt-detail-row:not(.-danger) i.dt-detail-row--go[aria-hidden='true']")
    # What takes the entry away stands last, in red, and leads nowhere: no arrow.
    expect(page).to have_css(".dt-detail-rows li:last-child a.dt-detail-row.-danger[href='/delete'][data-method='delete']",
                             text: "Delete")
    expect(page).not_to have_css(".dt-detail-row.-danger .dt-detail-row--go")
    # The word stays short; the name of the card follows for who does not see its heading.
    expect(page).to have_css(".dt-detail-row.-danger .dt-sr", text: I18n.t("custom.shared.detail.own_entry"))
  end

  it "leaves the card of the author out where there is nothing to do" do
    render_inline(described_class.new(resource: report))

    expect(page).not_to have_css(".dt-detail-own")
    expect(page).not_to have_css(".dt-detail-admin")
  end

  it "keeps what the administration may do in a card of its own, last" do
    render_inline(described_class.new(resource: report)) do |aside|
      aside.with_admin { "Administer" }
    end

    expect(page).to have_css("aside.sidebar > .js-studio-hide-on-preview:last-child .dt-detail-admin", text: "Administer")
  end

  it "shows the documents only where the module shows them and the entry has some" do
    expect(described_class.new(resource: report, documents: true).documents?).to be false

    allow(report).to receive(:documents).and_return(["plan.pdf"])

    expect(described_class.new(resource: report, documents: false).documents?).to be false
    expect(described_class.new(resource: report, documents: true).documents?).to be true
  end

  it "offers to follow the entry only to signed-in citizens" do
    render_inline(described_class.new(resource: report, follow: true))

    expect(page).not_to have_text(I18n.t("shared.follow"))
  end
end

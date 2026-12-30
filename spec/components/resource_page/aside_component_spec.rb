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

  context "with an entry that belongs to a phase" do
    let(:proposal) { create(:proposal) }

    before { proposal.projekt_phase.update!(active: true, start_date: 2.days.ago, end_date: 5.days.from_now) }

    it "says below the support who may take part" do
      render_inline(described_class.new(resource: proposal, share: share)) do |aside|
        aside.with_support { "the support area" }
      end

      expect(page).to have_css(".dt-detail-action > .dt-detail-support + section.dt-detail-conditions.-side + .dt-detail-share")
      expect(page).to have_css(".dt-detail-conditions h2", text: I18n.t("custom.shared.detail.conditions.title"))
      expect(page).to have_css(".dt-detail-conditions li", text: I18n.t("custom.shared.detail.conditions.account"))
    end

    it "leaves it out where the page says it elsewhere" do
      render_inline(described_class.new(resource: proposal, share: share, conditions: false))

      expect(page).not_to have_css(".dt-detail-conditions")
    end

    it "leaves it out once the phase has ended" do
      proposal.projekt_phase.update!(start_date: 10.days.ago, end_date: 2.days.ago)

      render_inline(described_class.new(resource: proposal, share: share))

      expect(page).not_to have_css(".dt-detail-conditions")
    end
  end

  it "has no conditions for an entry without a phase" do
    render_inline(described_class.new(resource: report, share: share))

    expect(page).not_to have_css(".dt-detail-conditions")
  end

  it "takes a card of the module itself in first, and what the module adds between support and sharing" do
    render_inline(described_class.new(resource: report, share: share)) do |aside|
      aside.with_lead { "where the poll stands" }
      aside.with_support { "the support area" }
      aside.with_module_area { "what the module adds" }
    end

    expect(page).to have_css("aside.sidebar > section.dt-detail-card.dt-detail-lead:first-child",
                             text: "where the poll stands")
    expect(page).to have_css(".dt-detail-lead + .dt-detail-action")
    expect(page).to have_css(".dt-detail-action > .dt-detail-support + .dt-detail-module + .dt-detail-share")
    expect(page).to have_css(".dt-detail-module", text: "what the module adds")
    # Unlike the support it stays in the card on a phone.
    expect(page).not_to have_css(".dt-detail-module .mobile-fixed-on-bottom-action")
    expect(page).not_to have_css(".dt-detail-module .proposal-page--votes")
  end

  it "keeps the first card where only the module adds something, and names nobody where the page does not" do
    render_inline(described_class.new(resource: report, author: false)) do |aside|
      aside.with_module_area { "what the module adds" }
    end

    expect(page).to have_css(".dt-detail-action > .dt-detail-module:only-child")
    expect(page).not_to have_css(".dt-detail-who")
    expect(page).not_to have_css(".dt-detail-lead")
  end

  it "has no first card without an author, a support, an addition or sharing" do
    render_inline(described_class.new(resource: report, author: false))

    expect(page).not_to have_css(".dt-detail-action")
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
  describe "a module without an author" do
    it "puts its key facts first into the card of the main action, and its own cards right after it" do
      render_inline(described_class.new(resource: report, author: false, share: share)) do |aside|
        aside.with_summary { "the key facts" }
        aside.with_support { "the main action" }
        aside.with_cards { "<section class='dt-detail-card further'>Contact</section>".html_safe }
      end

      expect(page).to have_css(".dt-detail-action > .dt-detail-summary:first-child", text: "the key facts")
      expect(page).to have_css(".dt-detail-action > .dt-detail-summary + .dt-detail-support")
      expect(page).not_to have_css(".dt-detail-who")
      expect(page).to have_css("aside.sidebar > .dt-detail-action + section.further", text: "Contact")
    end

    it "opens the card of the main action for the key facts alone" do
      render_inline(described_class.new(resource: report, author: false)) do |aside|
        aside.with_summary { "the key facts" }
      end

      expect(page).to have_css(".dt-detail-action .dt-detail-summary", text: "the key facts")
    end
  end

  describe "what the owner of the entry may do" do
    it "names the card after the entry and explains the rows below them" do
      render_inline(described_class.new(resource: report, own_title: "Your offer")) do |aside|
        aside.with_own_link(url: "/offers/1/edit", text: "Edit", icon: "fas fa-pen")
        aside.with_own_link(url: "/offers/1/deactivate", text: "Deactivate", icon: "fas fa-power-off",
                            danger: true, "aria-describedby": "hint")
        aside.with_own_note { "<span id='hint'>Hidden until you activate it again.</span>".html_safe }
      end

      card = page.find("section.dt-detail-card.dt-detail-own")
      expect(card).to have_css("h2.dt-detail-card--title", text: "Your offer")
      expect(card).to have_link "Edit: Your offer", href: "/offers/1/edit", exact: true
      expect(card).to have_css("a.dt-detail-row.-danger[aria-describedby='hint']", text: "Deactivate")
      expect(card).not_to have_css("a.-danger .dt-detail-row--go")
      expect(card).to have_css("p.dt-detail-card--note span#hint", text: "Hidden until you activate it again.")
    end

    it "keeps the common name of the card where the module gives none" do
      render_inline(described_class.new(resource: report)) do |aside|
        aside.with_own_link(url: "/edit", text: "Edit", icon: "fas fa-pen")
      end

      expect(page).to have_css(".dt-detail-own h2", text: I18n.t("custom.shared.detail.own_entry"))
      expect(page).not_to have_css(".dt-detail-own .dt-detail-card--note")
    end
  end
end

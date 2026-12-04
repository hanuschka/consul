require "rails_helper"

describe ResourcePage::SheetComponent, type: :component do
  let(:proposal) { create(:proposal, title: "A drinking fountain at the north gate") }
  let(:status) { create(:deficiency_report_status, title: "In progress", color: "#c98a04") }
  let(:report) { create(:deficiency_report, title: "Broken bench", status: status) }

  before do
    allow_any_instance_of(described_class).to receive(:projekt_feature?).and_return(true)
  end

  it "shows the project above the title and the text of the entry below it" do
    render_inline(described_class.new(resource: proposal)) { "The text of the entry" }

    expect(page).to have_css("article.dt-detail-sheet .dt-detail-body a.dt-detail-kicker",
                             text: proposal.projekt.name)
    expect(page).to have_css("h1.dt-detail-title", text: "A drinking fountain at the north gate")
    expect(page).to have_css(".dt-detail-text", text: "The text of the entry")
  end

  it "leaves the project out where a project does not link to itself" do
    allow_any_instance_of(described_class).to receive(:projekt_feature?).and_return(false)

    render_inline(described_class.new(resource: proposal))

    expect(page).not_to have_css(".dt-detail-kicker")
  end

  it "shows the line a module hands in above the title instead of the project" do
    render_inline(described_class.new(resource: proposal)) do |sheet|
      sheet.with_kicker { "Roads" }
    end

    expect(page).to have_css("div.dt-detail-kicker", text: "Roads")
    expect(page).not_to have_css("a.dt-detail-kicker")
  end

  def attach_image(owner, credits)
    image = owner.build_image(user: create(:user), credits: credits, title: "Picture")
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)
  end

  it "opens with a band in the pattern of the module where there is no picture at all" do
    render_inline(described_class.new(resource: report))

    expect(page).to have_css("article.dt-detail-sheet.-deficiency_report > .dt-detail-hero.-band")
    expect(page).to have_css(".dt-detail-hero.-band > .dt-detail-pills .resource-item--pill", text: "In progress")
    expect(page).not_to have_css(".dt-detail-pills.-inline")
    expect(page).not_to have_css(".dt-detail-hero img")
  end

  it "shows the map once: the crop of the card does not open a sheet whose foot is the map" do
    report.map_location.card_image.attach(io: File.open(file_fixture("clippy.jpg")), filename: "map.jpg",
                                          content_type: "image/jpeg")

    render_inline(described_class.new(resource: report.reload, place: true))

    expect(page).to have_css(".dt-detail-hero.-band")
    expect(page).not_to have_css(".dt-detail-hero .resource-image")
    expect(page).to have_css(".dt-detail-place", count: 1)
  end

  it "opens with the picture of the project where the entry has no photo" do
    attach_image(proposal.projekt.page, "City archive")

    render_inline(described_class.new(resource: proposal.reload))

    expect(page).to have_css(".dt-detail-hero.-projekt .resource-image.-fallback img.resource-image--main[alt='']")
    expect(page).to have_css(".dt-detail-hero.-projekt .image-credit-label", text: "City archive")
    expect(page).not_to have_css(".dt-detail-hero a.glightbox")
  end

  it "says below the text who may take part, for an entry that belongs to a phase" do
    proposal.projekt_phase.update!(active: true, start_date: 2.days.ago, end_date: 5.days.from_now)

    render_inline(described_class.new(resource: proposal)) { "Text" }

    expect(page).to have_css(".dt-detail-body > .dt-detail-text + .dt-detail-conditions h2")
  end

  it "leaves the conditions out where the page asks for it" do
    proposal.projekt_phase.update!(active: true, start_date: 2.days.ago, end_date: 5.days.from_now)

    render_inline(described_class.new(resource: proposal, conditions: false)) { "Text" }

    expect(page).not_to have_css(".dt-detail-conditions")
  end

  it "puts the pills above the title where the module shows no images" do
    render_inline(described_class.new(resource: report, image: false))

    expect(page).not_to have_css(".dt-detail-hero")
    expect(page).to have_css(".dt-detail-body .dt-detail-pills.-inline .resource-item--pill", text: "In progress")
  end

  it "shows the image on top with the pills over it and opens it in full on a click" do
    image = report.build_image(user: report.author, credits: "Anna Example")
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)

    render_inline(described_class.new(resource: report.reload))

    expect(page).to have_css(".dt-detail-hero a.glightbox.dt-detail-hero--link img.resource-image--main")
    expect(page).to have_css(".dt-detail-hero > .dt-detail-pills .resource-item--pill", text: "In progress")
    expect(page).to have_css(".dt-detail-hero .image-credit-label", text: "Anna Example")
    expect(page).not_to have_css(".dt-detail-pills.-inline")
  end

  it "names the author and leaves the date to the author line" do
    render_inline(described_class.new(resource: proposal, date: Time.zone.local(2026, 12, 2, 10)))

    expect(page).to have_css(".dt-detail-author .resource-item--author", text: proposal.author.name)
    expect(page).not_to have_css(".dt-detail-date")
  end

  it "says when the entry came in where no author line does" do
    allow(proposal).to receive(:submitted_anonymously?).and_return(true)

    render_inline(described_class.new(resource: proposal, date: Time.zone.local(2026, 12, 2, 10)))

    expect(page).not_to have_css(".dt-detail-author")
    expect(page).to have_css(".dt-detail-date", text: I18n.t("custom.shared.author.submitted_on"))
    expect(page).to have_css(".dt-detail-date time[datetime='2026-12-02']")
  end

  it "lists the short facts a module hands in below the author" do
    render_inline(described_class.new(resource: proposal)) do |sheet|
      sheet.with_fact { "Costs about 2,000 Euro" }
      sheet.with_fact { "The author carries it out" }
    end

    expect(page).to have_css("ul.dt-detail-facts li", count: 2)
    expect(page).to have_css("ul.dt-detail-facts li", text: "Costs about 2,000 Euro")
  end

  describe "the chip to the comments" do
    it "invites to the first comment and stands alone where the entry has no topics" do
      render_inline(described_class.new(resource: proposal, comments: true))

      expect(page).to have_css(".dt-detail-topics.-chip-only a.dt-detail-comments-chip[href='#comments']",
                               text: I18n.t("custom.shared.detail.comment_first"))
      expect(page).to have_css(".dt-detail-comments-chip i[aria-hidden='true']")
    end

    it "counts the comments" do
      create_list(:comment, 2, commentable: proposal)

      render_inline(described_class.new(resource: proposal, comments: true))

      expect(page).to have_css(".dt-detail-comments-chip",
                               text: I18n.t("custom.shared.detail.comments_count", count: 2))
    end

    it "is left out where the entry takes no comments" do
      render_inline(described_class.new(resource: proposal))

      expect(page).not_to have_css(".dt-detail-comments-chip")
      expect(page).not_to have_css(".dt-detail-topics")
    end
  end

  describe "the video" do
    before { proposal.update_column(:video_url, "https://www.youtube.com/watch?v=abcdefghijk") }

    it "stands below the text, loaded only after consent where the instance asks for it" do
      Setting["extended_feature.gdpr.two_click_iframe_solution"] = true

      render_inline(described_class.new(resource: proposal)) { "The text" }

      expect(page).to have_css(".dt-detail-text .dt-detail-video .js-iframe-consent-button")
      expect(page).to have_css(".dt-detail-video iframe[src=''][data-src*='youtube']")
    end

    it "is left to the side column where the phase offers it as a link" do
      render_inline(described_class.new(resource: proposal, video: false)) { "The text" }

      expect(page).not_to have_css(".dt-detail-video")
    end
  end
  describe "what a module without an author hands in" do
    it "shows a status and linked chips below the title, named for who does not see them" do
      render_inline(described_class.new(resource: proposal, author: false, chips_label: "Topics")) do |sheet|
        sheet.with_status_chip { "New" }
        sheet.with_chip(text: "Mobility", url: "/plans?topics=1", icon: "fas fa-tag", rel: "nofollow")
        sheet.with_chip(text: "Building")
      end

      expect(page).to have_css("h1.dt-detail-title + .dt-detail-chips")
      expect(page).to have_css(".dt-detail-chips > span.dt-detail-chip.-status", text: "New")
      expect(page).to have_css(".dt-detail-chips > .dt-sr", text: "Topics:")
      expect(page).to have_css(".dt-detail-chips--list li a.dt-detail-chip[href='/plans?topics=1'][rel='nofollow']",
                               text: "Mobility")
      expect(page).to have_css(".dt-detail-chips--list li a .fa-tag[aria-hidden='true']")
      expect(page).to have_css(".dt-detail-chips--list li span.dt-detail-chip", text: "Building")
      expect(page).not_to have_css(".resource-item--author")
    end

    it "lists short facts with a symbol, the name of each said to who does not see the symbol" do
      render_inline(described_class.new(resource: proposal, author: false)) do |sheet|
        sheet.with_meta_item(icon: "map-marker-alt", text: "Lobeda", label: "Districts", class: "-district")
        sheet.with_meta_item(icon: "calendar", text: "Updated on 14.03.2026")
      end

      items = page.all(".dt-detail-meta li")
      expect(items.map { |item| item.text.squish }).to eq ["Districts: Lobeda", "Updated on 14.03.2026"]
      expect(page).to have_css(".dt-detail-meta li.-district i.fas.fa-map-marker-alt[aria-hidden='true']")
    end

    it "names the text for who does not see that it is the summary" do
      render_inline(described_class.new(resource: proposal, text_title: "Summary")) { "The text" }

      expect(page).to have_css(".dt-detail-text > h2.dt-sr:first-child", text: "Summary")
    end

    it "puts further sections below the text and the place at the foot, the address above the map" do
      create(:map_location, mappable: proposal)

      render_inline(described_class.new(resource: proposal.reload,
                                        place: { heading_text: "Approximate location", address: "Paradiesgasse 4" })) do |sheet|
        sheet.with_sections { "<section class='further'>More</section>".html_safe }
        "The text"
      end

      expect(page).to have_css(".dt-detail-sheet > .dt-detail-body + section.further + .dt-detail-place.-with-head")
      expect(page).to have_css(".dt-detail-place-head h2.dt-detail-place-head--title", text: "Approximate location")
      expect(page).to have_css(".dt-detail-place-head--address", text: "Paradiesgasse 4")
      # The address prints, the map does not.
      expect(page).not_to have_css(".dt-detail-place.not-print")
      expect(page).to have_css(".dt-detail-place-head + .dt-detail-place-map.not-print .map_location", visible: :all)
    end
  end
end

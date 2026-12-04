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

  it "puts the pills of the card above the title while there is no image to float over" do
    render_inline(described_class.new(resource: report))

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
end

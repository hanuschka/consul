require "rails_helper"

describe ResourcePage::SheetComponent, type: :component do
  let(:proposal) { create(:proposal, title: "A drinking fountain at the north gate") }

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

  it "puts the pills above the title while there is no image to float over" do
    render_inline(described_class.new(resource: proposal)) do |sheet|
      sheet.with_pills { "Idea" }
    end

    expect(page).not_to have_css(".dt-detail-hero")
    expect(page).to have_css(".dt-detail-body .dt-detail-pills.-inline", text: "Idea")
  end

  it "shows the image on top with the pills over it and opens it in full on a click" do
    image = proposal.build_image(user: proposal.author, credits: "Anna Example")
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)

    render_inline(described_class.new(resource: proposal.reload)) do |sheet|
      sheet.with_pills { "Idea" }
    end

    expect(page).to have_css(".dt-detail-hero a.glightbox.dt-detail-hero--link img.resource-image--main")
    expect(page).to have_css(".dt-detail-hero > .dt-detail-pills", text: "Idea")
    expect(page).to have_css(".dt-detail-hero .image-credit-label", text: "Anna Example")
    expect(page).not_to have_css(".dt-detail-pills.-inline")
  end

  it "says when the entry came in where no author line does" do
    render_inline(described_class.new(resource: proposal, date: Time.zone.local(2026, 12, 2, 10)))

    expect(page).to have_css(".dt-detail-date", text: I18n.t("custom.shared.author.submitted_on"))
    expect(page).to have_css(".dt-detail-date time[datetime='2026-12-02']")
  end

  it "leaves the date to the author line" do
    render_inline(described_class.new(resource: proposal, date: Time.zone.local(2026, 12, 2, 10))) do |sheet|
      sheet.with_author { "Anna" }
    end

    expect(page).to have_css(".dt-detail-author", text: "Anna")
    expect(page).not_to have_css(".dt-detail-date")
  end
end

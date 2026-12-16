require "rails_helper"

describe Sidebar::PlatformActivityComponent, type: :component do
  def stub_counts(projekts: 0, proposals: 0, debates: 0, polls: 0, comments: 0)
    allow_any_instance_of(Sidebar::PlatformActivityComponent).to receive_messages(
      projekts_count: projekts, proposals_count: proposals, debates_count: debates, polls_count: polls
    )
    allow(Comment).to receive(:count).and_return(comments)
  end

  it "makes a link of every row with a list behind it and marks it with an arrow" do
    stub_counts(projekts: 1234, debates: 3, comments: 4)

    render_inline(Sidebar::PlatformActivityComponent.new)

    expect(page).to have_css("ul.home-activity--links a.home-activity--row", count: 2)
    expect(page).to have_css("a.home-activity--row[href='/projekts'] .home-activity--count", text: "1.234")
    expect(page).to have_css("a.home-activity--row[href='/debates']")
    expect(page).to have_css("a.home-activity--row i.home-activity--arrow[aria-hidden='true']", count: 2)
  end

  it "leaves the number of comments as plain text without an arrow, apart from the links" do
    stub_counts(projekts: 2, comments: 4)

    render_inline(Sidebar::PlatformActivityComponent.new)

    expect(page).to have_css("dl.home-activity--plain .home-activity--row", count: 1)
    expect(page).to have_css("dl.home-activity--plain dd.home-activity--count", text: "4")
    expect(page).not_to have_css(".home-activity--plain a")
    expect(page).not_to have_css(".home-activity--plain .home-activity--arrow")
    expect(page).not_to have_css(".home-activity--links", text: I18n.t("custom.general.resource_names.comments"))
  end

  it "leaves out what the platform does not have yet" do
    stub_counts(projekts: 2)

    render_inline(Sidebar::PlatformActivityComponent.new)

    expect(page).to have_css("a.home-activity--row", count: 1)
    expect(page).not_to have_css(".home-activity--plain")
  end

  it "counts only proposals that are accepted" do
    allow_any_instance_of(Sidebar::PlatformActivityComponent).to receive_messages(
      projekts_count: 0, debates_count: 0, polls_count: 0
    )
    create(:proposal)
    create(:proposal, admin_accepted: false)

    render_inline(Sidebar::PlatformActivityComponent.new)

    expect(page).to have_css("a.home-activity--row[href='/proposals'] .home-activity--count", text: "1")
  end

  it "is not rendered while there is nothing to count" do
    stub_counts

    render_inline(Sidebar::PlatformActivityComponent.new)

    expect(page).not_to have_css(".home-activity")
  end
end

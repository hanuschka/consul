require "rails_helper"

# Between the link back and the sheet of a detail page stands the welcome text of the client.
# Left empty it takes no room: a visitor sees the sheet right below the link, and so does an
# admin in the user view, where the frame of the empty block is still in the page.
describe "Gap below the link back on a detail page with an empty welcome text", type: :system do
  let(:report) { create(:deficiency_report) }

  before { set_setting("process.deficiency_reports", "active") }

  def gap_below_link_back
    page.evaluate_script(<<~JS)
      Math.round(
        document.querySelector("main.dt-detail .dt-detail-sheet").getBoundingClientRect().top -
        document.querySelector(".dt-detail-intro a.back").getBoundingClientRect().bottom
      )
    JS
  end

  def visitor_gap
    visit deficiency_report_path(report)

    expect(page).to have_css ".dt-detail-intro a.back"

    gap_below_link_back
  end

  it "is the same for an admin in the user view as for a visitor" do
    expected_gap = visitor_gap

    login_as(create(:administrator).user)
    visit deficiency_report_path(report)

    expect(page).to have_css ".dt-detail-intro .content-block-empty-hint-wrap.is-content-empty"

    find(".js-user-view-button").click

    expect(page).to have_css "body.-preview-mode"
    expect(page).to have_no_css ".dt-detail-intro .content-block-empty-hint", visible: :visible
    expect(gap_below_link_back).to eq expected_gap
  end

  # The studio reads the block back through innerHTML, which writes a non-breaking space as
  # the entity: such a block has to count as empty there too, or the hint and the gap return.
  it "counts a block with only non-breaking spaces as empty in the studio" do
    login_as(create(:administrator).user)
    visit deficiency_report_path(report)

    expect(page).to have_css ".dt-detail-intro .content-block-empty-hint-wrap"

    ["<p>&nbsp;</p>", "<p>&#160; &nbsp;</p>"].each do |html|
      expect(content_empty_in_studio?(html)).to be true
    end

    expect(content_empty_in_studio?("<p>Bahnhof&nbsp;Nord</p>")).to be false
  end

  def content_empty_in_studio?(html)
    page.evaluate_script("App.Studio.ContentBlocks.Crud.isContentEmpty(#{html.to_json})")
  end
end

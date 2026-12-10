require "rails_helper"

describe ResourcePage::DetailComponent, type: :component do
  let(:report) { create(:deficiency_report, title: "Broken bench") }

  it "frames the entry: the way back above, the entry beside the side column" do
    render_inline(described_class.new(resource: report)) do |detail|
      detail.with_intro { "the way back" }
      "the entry"
    end

    expect(page).to have_css("main.resource-page.dt-detail[class='resource-page dt-detail']")
    expect(page).to have_css("main > ##{ActionView::RecordIdentifier.dom_id(report)} .dt-detail-intro", text: "the way back")
    expect(page).to have_css("main .flex-layout > .main-column", text: "the entry")
  end

  it "takes the classes a module keeps rules of its own under" do
    render_inline(described_class.new(resource: report, html_class: "dt-poll dt-poll-sub")) { "the entry" }

    expect(page).to have_css("main.resource-page.dt-detail.dt-poll.dt-poll-sub")
  end
end

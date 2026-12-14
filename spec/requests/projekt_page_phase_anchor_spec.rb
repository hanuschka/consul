require "rails_helper"

# Buttons in content blocks, the button of the sidebar and the links in mails and newsletters
# jump to #filter-subnav. The bar of tabs carries that id; with one phase there is no bar, so the
# page keeps an empty mark with that id, in both designs, and only one.
describe "The target of the jump links to a phase", type: :request do
  let(:phase) { create(:formular_phase, active: true, start_date: 1.week.ago, end_date: 1.week.from_now) }
  let(:path) { page_path(phase.projekt.page.slug) }

  def anchors
    response.body.scan('id="filter-subnav"').size
  end

  it "stays on the page with one phase" do
    get path

    expect(anchors).to eq 1
  end

  it "is the bar of tabs alone with two phases" do
    create(:comment_phase, projekt: phase.projekt, active: true)

    get path

    expect(anchors).to eq 1
    expect(response.body).to include('<ul id="filter-subnav"')
  end

  describe "in the old design" do
    before { allow(Setting).to receive(:new_design_enabled?).and_return(false) }

    it "stays on the page with one phase" do
      get path

      expect(anchors).to eq 1
    end
  end
end

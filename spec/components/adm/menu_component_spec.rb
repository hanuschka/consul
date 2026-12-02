require "rails_helper"

describe Adm::MenuComponent, type: :component, controller: Adm::BaseController do
  let(:configured) { true }

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(configured)
  end

  def render_menu_for(user)
    allow(vc_test_controller).to receive(:current_user).and_return(user)

    with_request_url("/adm") { render_inline(described_class.new) }
  end

  def mitmachbox_link
    page.first("a[href='/adm/mitmachbox']", minimum: 0)
  end

  describe "Mitmachbox" do
    it "is not an item of the main admin menu: it is an area of its own in the icon rail" do
      render_menu_for(create(:administrator).user)

      expect(mitmachbox_link).to be_nil
    end
  end
end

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

  describe "Mitmachbox item" do
    it "is a top-level item for an administrator of a connected instance" do
      render_menu_for(create(:administrator).user)

      expect(mitmachbox_link&.text).to include(I18n.t("adm.menu.items.mitmachbox"))
      expect(page).to have_css("nav.adm-menu > ul > li > a[href='/adm/mitmachbox']")
    end

    it "is absent for a user who is not an administrator" do
      render_menu_for(create(:moderator).user)

      expect(mitmachbox_link).to be_nil
    end

    context "without a configured Mitmachbox" do
      let(:configured) { false }

      it "is absent for an administrator" do
        render_menu_for(create(:administrator).user)

        expect(mitmachbox_link).to be_nil
      end
    end
  end
end

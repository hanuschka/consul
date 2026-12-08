require "rails_helper"

describe ApplicationHelper do
  describe "#back_link_to" do
    it "names the link by its text only and hides the arrow from screen readers" do
      link = Nokogiri::HTML::DocumentFragment.parse(helper.back_link_to("/offers", "Back to the overview")).at_css("a.back")

      expect(link["href"]).to eq "/offers"
      expect(link.text.squish).to eq "Back to the overview"
      expect(link.at_css(".icon-angle-left")["aria-hidden"]).to eq "true"
    end
  end
end

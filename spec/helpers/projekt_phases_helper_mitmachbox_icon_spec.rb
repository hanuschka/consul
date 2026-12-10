require "rails_helper"

describe ProjektPhasesHelper do
  describe "#phase_icon_class" do
    it "gives the Mitmachbox phase the mark of mitmachboxen.de" do
      expect(helper.phase_icon_class(build(:mitmachbox_phase))).to eq "fa-mitmachbox"
    end

    it "draws the mark from an image of its own" do
      expect(Rails.root.join("app/assets/images/mitmachbox/mark.svg")).to exist
    end
  end
end

require "rails_helper"

describe Budget::Investment do
  describe "#review_result" do
    ["", "<p></p>", "<p>&nbsp;</p>", "<p><br></p>\n<p> </p>"].each do |empty|
      it "is nothing where the editor sends #{empty.inspect}" do
        expect(described_class.new(review_result: empty).review_result).to be_nil
      end
    end

    it "keeps text and pictures as they were entered" do
      ["<p>Built in <strong>spring</strong></p>", "<p><img src=\"/plan.png\"></p>"].each do |html|
        expect(described_class.new(review_result: html).review_result).to eq html
      end
    end
  end
end

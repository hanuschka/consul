require "rails_helper"

describe CsvServices::BaseService do
  let(:service) { described_class.new }

  describe "#sanitize_for_csv" do
    it "puts a caret in place of a leading equals, plus, minus or at sign" do
      expect(service.sanitize_for_csv("=SUM(A1:A9)")).to eq "^SUM(A1:A9)"
      expect(service.sanitize_for_csv("+49 171 1234567")).to eq "^49 171 1234567"
      expect(service.sanitize_for_csv("-5")).to eq "^5"
      expect(service.sanitize_for_csv("@erika")).to eq "^erika"
    end

    it "guards the start of every line of a text" do
      expect(service.sanitize_for_csv("Hallo\n=SUM(A1:A9)")).to eq "Hallo\n^SUM(A1:A9)"
    end

    it "leaves the signs alone inside a text" do
      expect(service.sanitize_for_csv("a=b, c+d, e-f, g@h")).to eq "a=b, c+d, e-f, g@h"
    end

    it "turns a missing value into an empty text" do
      expect(service.sanitize_for_csv(nil)).to eq ""
    end
  end
end

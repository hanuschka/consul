require "rails_helper"

describe Tag do
  describe ".search" do
    it "treats characters that unaccent turns into an apostrophe as plain text" do
      Tag.create!(name: "Umwelt")

      expect(Tag.search("ʹ><asdf x＇y a′b").map(&:name)).to be_empty
      expect(Tag.search("Umweʹ").map(&:name)).to eq ["Umwelt"]
    end
  end
end

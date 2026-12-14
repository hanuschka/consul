require "rails_helper"

describe Searchable do
  before { allow(SearchDictionarySelector).to receive(:call).and_return("german") }

  describe ".pg_search_any_word" do
    it "treats characters that unaccent turns into an apostrophe as plain text" do
      create(:projekt, name: "Spielplatz am Stadtpark")

      expect(Projekt.pg_search_any_word("ʹ><asdf x＇y a′b").map(&:name)).to be_empty
      expect(Projekt.pg_search_any_word("Spielplatz ʹ").map(&:name)).to eq ["Spielplatz am Stadtpark"]
    end
  end
end

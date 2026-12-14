require "rails_helper"

# Small guards of the Mitmachbox evaluation that have no page of their own.
describe "Mitmachbox evaluation: English copy and migration" do
  it "names the places of a survey 'Survey locations' everywhere in the English evaluation copy" do
    english = I18n.t("adm.projekts.projekts.evaluation", locale: :en)
    texts = english.to_s

    expect(english.dig(:pdf_options, :sections, :channels)).to eq "Survey locations"
    expect(texts).not_to match(/collection place/i)
  end

  it "writes the migration of the Mitmachbox sections for the Rails version of its predecessors" do
    path = Dir[Rails.root.join("db/migrate/20261127120000_*.rb")].first

    expect(File.read(path)).to include("ActiveRecord::Migration[7.2]")
  end
end

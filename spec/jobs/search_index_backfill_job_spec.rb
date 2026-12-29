require "rails_helper"

describe SearchIndexBackfillJob do
  it "indexes only the records without search text" do
    projekt = create(:projekt, name: "Stadtteilfest")
    create(:site_customization_content_block, projekt: projekt, body: "<p>Wasserspielplatz</p>")
    indexed_projekt = create(:projekt, name: "Sommerkonzert")
    Projekt.where(id: projekt.id).update_all(search_text: nil, tsv: nil)
    Projekt.where(id: indexed_projekt.id).update_all(search_text: "already indexed")

    SearchIndexBackfillJob.perform_now

    expect(Projekt.search("Wasserspielplatz")).to eq [projekt]
    expect(indexed_projekt.reload.search_text).to eq "already indexed"
  end
end

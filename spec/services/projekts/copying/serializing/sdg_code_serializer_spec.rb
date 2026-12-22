require "rails_helper"

describe Projekts::Copying::Serializing::SDGCodeSerializer do
  let(:serializer) { Projekts::Copying::Serializing::SDGCodeSerializer }
  let(:projekt) { create(:projekt) }
  let!(:goal) { create(:own_sdg_goal, short_code: "S1", own_title: "Gesundes Leben") }
  let(:nodes) do
    JSON.parse(serializer.call(source: Projekt.find(projekt.id)).to_json)
  end

  before do
    projekt.related_sdg_list = "11, 11.2"
    SDG::Relation.create!(related_sdg: goal, relatable: projekt)
  end

  it "carries the assignments of both lists" do
    expect(serializer.resolve(nodes)).to contain_exactly(SDG::Goal[11], SDG::Target["11.2"], goal)
  end

  it "does not mistake another municipality's goal with the same short code" do
    nodes
    goal.update!(own_title: "Sicher leben")

    expect(serializer.resolve(nodes)).to contain_exactly(SDG::Goal[11], SDG::Target["11.2"])
  end
end

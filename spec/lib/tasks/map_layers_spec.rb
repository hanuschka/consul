require "rails_helper"

describe "map_layers:standard_tiles" do
  let(:task) { Rake::Task["map_layers:standard_tiles"] }

  before { task.reenable }

  it "changes the layers with the regular OpenStreetMap picture and reports how many" do
    regular = MapLayer.create!(name: "OpenStreetMap", protocol: "regular", base: true,
                               provider: "https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png")
    own = MapLayer.create!(name: "Stadtplan", protocol: "regular", base: true,
                           provider: "https://tiles.example.org/{z}/{x}/{y}.png")

    expect { task.invoke }.to output("1 map layers changed to the standard map picture\n").to_stdout

    expect(regular.reload).to be_standard_tiles
    expect(own.reload).not_to be_standard_tiles
  end
end

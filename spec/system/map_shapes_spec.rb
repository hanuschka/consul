require "rails_helper"

# Areas and lines on the maps of the redesigned frontend: rounder, with a light edge, the drag
# handles in the colour of the map, and while drawing a solid line with a dotted look ahead
# (maps/leaflet.js shapeStyle, custom/map_shapes.js, custom_new_design/map_shapes.scss).
describe "Areas and lines on the map", type: :system do
  let(:admin) { create(:administrator).user }
  let(:map) { ".offer-form .map_location" }

  def on_map(script)
    page.evaluate_script(<<~JS)
      (function() {
        var element = document.querySelector("#{map}");
        var instance = App.Map.maps.find(function(candidate) { return candidate.element === element; });
        #{script}
      })()
    JS
  end

  def paths
    on_map(<<~JS)
      return Array.prototype.map.call(element.querySelectorAll(".leaflet-overlay-pane path"), function(path) {
        return { classes: path.getAttribute("class"), width: path.getAttribute("stroke-width"),
                 dash: path.getAttribute("stroke-dasharray"), d: path.getAttribute("d") };
      });
    JS
  end

  # The page scripts read the CSRF meta tag, which is only rendered with forgery protection on.
  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before do
    create(:offer_category, :offer_type, name: "Kurs")
    create(:offer_category, :social_area, name: "Nord")
    login_as(admin)
    visit new_offer_path
    expect(page).to have_css("#{map}.leaflet-container")
  end

  it "draws an area and a line round, the line a little thicker, and keeps the points" do
    on_map(<<~JS)
      instance.map.setView(instance.map.getCenter(), 15, { animate: false });
      var centre = instance.map.getCenter();
      var a = function(dx, dy) { return [centre.lng + dx, centre.lat + dy]; };
      instance.renderFeatureCollection({ type: "FeatureCollection", features: [
        { type: "Feature", properties: {}, geometry: { type: "Polygon",
          coordinates: [[a(-0.004, 0.002), a(0.002, 0.003), a(0.003, -0.002), a(-0.003, -0.003), a(-0.004, 0.002)]] } },
        { type: "Feature", properties: {}, geometry: { type: "LineString",
          coordinates: [a(0.004, -0.003), a(0.005, 0), a(0.004, 0.003)] } }
      ] }, instance.clusterGroup);
    JS

    area = paths.find { |path| path["classes"].to_s.include?("dt-shape-area") }
    line = paths.find { |path| path["classes"].to_s.include?("dt-shape-line") }

    expect(area["width"]).to eq "3"
    expect(line["width"]).to eq "4"
    expect(area["d"]).to include("Q")
    expect(line["d"]).to include("Q")
    expect(page.evaluate_script("getComputedStyle(document.querySelector('#{map} .leaflet-overlay-pane svg')).filter"))
      .to include("drop-shadow")
  end

  it "shows the drag handles in the colour of the map" do
    on_map(<<~JS)
      var centre = instance.map.getCenter();
      var area = L.polygon([[centre.lat + 0.002, centre.lng - 0.003], [centre.lat + 0.002, centre.lng + 0.003],
                            [centre.lat - 0.002, centre.lng]], instance.shapeStyle(instance.defaultFeatureColor, "Polygon"));
      area.addTo(instance.map);
      area.pm.enable();
    JS

    expect(page).to have_css("#{map} .marker-icon:not(.marker-icon-middle):not(.cursor-marker)", minimum: 3)

    colours = on_map(<<~JS)
      var probe = document.createElement("span");
      probe.style.color = instance.defaultFeatureColor;
      document.body.appendChild(probe);
      var expected = getComputedStyle(probe).color;
      probe.remove();
      var handle = element.querySelector(".marker-icon:not(.marker-icon-middle):not(.cursor-marker)");
      return [getComputedStyle(handle).borderTopColor, expected, getComputedStyle(handle).width];
    JS

    expect(colours[0]).to eq colours[1]
    expect(colours[2]).to eq "16px"
  end

  it "draws the sections set so far solid and the line to the pointer dotted" do
    on_map(<<~JS)
      var centre = instance.map.getCenter();
      instance.map.pm.enableDraw("Polygon");
      [[0.002, -0.003], [0.002, 0.003], [-0.002, 0.003]].forEach(function(step) {
        instance.map.fire("click", { latlng: L.latLng(centre.lat + step[0], centre.lng + step[1]) });
      });
      instance.map.fire("mousemove", { latlng: L.latLng(centre.lat - 0.002, centre.lng - 0.003) });
    JS

    drawn = paths.reject { |path| path["classes"].to_s.include?("dt-shape") }
    solid = drawn.find { |path| path["dash"].nil? }
    dotted = drawn.find { |path| path["dash"] == "0.1, 8" }

    expect(solid["width"]).to eq "3"
    expect(solid["d"]).to include("Q")
    expect(dotted).to be_present
  end
end

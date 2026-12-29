require "rails_helper"

# The preview tile of the form shows the crop of the map the saved card will
# carry (MapLocations::CardImageService). The map libraries are not loaded
# here: the form is asked for the picture it would draw.
describe "Crop of the map in the preview of a form", type: :system do
  def preview_place(map_class:, style: nil, token: nil)
    visit root_path

    page.evaluate_script(<<~JS)
      (function() {
        var form = Object.create(App.UserResourcesSheetForm);
        var map = document.createElement("div");

        map.className = "#{map_class}";
        map.dataset.mapboxStyleId = "#{style}";
        map.dataset.mapboxPublicToken = "#{token}";

        form.placeMap = map;
        form.placeInput = { value: JSON.stringify({ type: "FeatureCollection", features: [{
          type: "Feature", properties: {}, geometry: { type: "Point", coordinates: [11.5755, 48.1372] }
        }] }) };
        form.failedPlaceKey = null;

        return form.previewPlace();
      })()
    JS
  end

  # Regression: on a Mapbox map the preview showed no crop, it was drawn from
  # the tiles of a Leaflet layer alone.
  it "is one picture from Mapbox in the style of the map, the one the saved card gets" do
    place = preview_place(map_class: "map mapbox", style: "mapbox://styles/townhall/streets123",
                          token: "pk.public")

    expect(place["parts"]).to eq [{
      "url" => "https://api.mapbox.com/styles/v1/townhall/streets123/static/11.5755,48.1372,15,0,0/590x355" \
               "?access_token=pk.public&attribution=false",
      "left" => 0, "top" => 0, "width" => 590, "height" => 355
    }]
  end

  it "is left out on a Mapbox map without a style or a key" do
    expect(preview_place(map_class: "map mapbox", style: "", token: "pk.public")).to be_nil
    expect(preview_place(map_class: "map mapbox", style: "mapbox://styles/townhall/streets123",
                         token: "")).to be_nil
  end
end

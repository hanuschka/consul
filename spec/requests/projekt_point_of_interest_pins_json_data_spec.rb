require "rails_helper"

describe "Popup data of a point-of-interest pin", type: :request do
  let(:phase) do
    create(:point_of_interest_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now)
      .tap { |phase| phase.projekt.update!(activated: true) }
  end
  let(:category) do
    ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: "Wickelort",
                                           color: "#004a83", icon: "baby")
  end

  def create_pin(**attributes)
    phase.projekt_point_of_interest_pins.create!(
      { author: create(:user), projekt_point_of_interest_category: category,
        map_location_attributes: { latitude: 50.928, longitude: 11.589, zoom: 15 }}.merge(attributes)
    )
  end

  def popup_data(pin)
    get json_data_projekt_point_of_interest_pin_path(pin), as: :json
    response.parsed_body
  end

  it "returns the details a member of staff entered" do
    pin = create_pin(title: "Rats-Apotheke", address: "Markt 2, 07743 Jena",
                     description: "Am Tresen fragen.", created_by_staff: true)
    image = pin.build_image(user: pin.author, title: "Apotheke")
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)

    data = popup_data(pin)

    expect(data).to include(
      "resource_type" => "projekt_point_of_interest_pin", "id" => pin.id, "title" => "Rats-Apotheke",
      "category_name" => "Wickelort", "address" => "Markt 2, 07743 Jena",
      "description" => "Am Tresen fragen.", "created_by_staff" => true
    )
    expect(data["image_url"]).to be_present
  end

  it "returns empty fields as nil and no image" do
    data = popup_data(create_pin)

    expect(data).to include("title" => nil, "address" => nil, "description" => nil, "image_url" => nil,
                            "category_name" => "Wickelort", "created_by_staff" => false)
  end

  it "returns texts as typed and leaves escaping to the card" do
    data = popup_data(create_pin(title: "<b>x</b>", created_by_staff: true))

    expect(data["title"]).to eq "<b>x</b>"
  end

  it "returns no category name for a pin without category" do
    data = popup_data(create_pin(projekt_point_of_interest_category: nil))

    expect(data["category_name"]).to be_nil
  end

  it "answers not found for a pin of a phase the public cannot see" do
    phase.update!(active: false)

    get json_data_projekt_point_of_interest_pin_path(create_pin), as: :json

    expect(response).to have_http_status(:not_found)
  end
end

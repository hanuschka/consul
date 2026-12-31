require "rails_helper"

describe ProjektPointOfInterestPin do
  let(:phase) { create(:point_of_interest_phase) }

  def build_pin(**attributes)
    phase.projekt_point_of_interest_pins.new(
      { author: create(:user), map_location_attributes: { latitude: 50.928, longitude: 11.589, zoom: 15 }}
        .merge(attributes)
    )
  end

  describe "details" do
    it "stores title, address and description" do
      pin = build_pin(title: "Rats-Apotheke", address: "Markt 2, 07743 Jena",
                      description: "Am Tresen fragen.", created_by_staff: true)

      expect(pin.save).to be true
      expect(pin.reload).to have_attributes(
        title: "Rats-Apotheke", address: "Markt 2, 07743 Jena", description: "Am Tresen fragen."
      )
    end

    it "translates the title" do
      pin = build_pin(created_by_staff: true)
      Globalize.with_locale(:de) { pin.title = "Rats-Apotheke" }
      Globalize.with_locale(:en) { pin.title = "Council pharmacy" }
      pin.save!

      expect(Globalize.with_locale(:en) { pin.reload.title }).to eq "Council pharmacy"
    end

    it "can have an image" do
      pin = build_pin(created_by_staff: true)

      expect(pin.build_image).to be_a(Image)
    end
  end

  describe "category" do
    it "accepts a category of the pin's phase" do
      category = ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: "Wickelort",
                                                        color: "#004a83", icon: "baby")

      expect(build_pin(projekt_point_of_interest_category: category)).to be_valid
    end

    it "rejects a category of another phase" do
      other_category = ProjektPointOfInterestCategory.create!(
        projekt_phase: create(:point_of_interest_phase), name: "Fremd", color: "#004a83", icon: "baby"
      )
      pin = build_pin(projekt_point_of_interest_category: other_category)

      expect(pin).not_to be_valid
      expect(pin.errors[:projekt_point_of_interest_category]).to be_present
    end
  end

  describe "short text of citizen pins" do
    it "allows 150 characters" do
      expect(build_pin(description: "a" * 150)).to be_valid
    end

    it "rejects 151 characters" do
      pin = build_pin(description: "a" * 151)

      expect(pin).not_to be_valid
      expect(pin.errors[:description]).to be_present
    end

    it "counts a line break as one character, as the browser does" do
      expect(build_pin(description: "#{"a" * 148}\r\na")).to be_valid
    end

    it "does not limit the description of staff pins" do
      expect(build_pin(description: "a" * 151, created_by_staff: true)).to be_valid
    end
  end

  describe "pin limit per user" do
    let(:author) { create(:user) }

    def set_limit(value)
      phase.settings.find_or_initialize_by(key: "option.general.max_number_of_pins_per_user")
           .update!(value: value)
      phase.reload
    end

    before { set_limit("1") }

    it "still stops a citizen from setting a second pin" do
      build_pin(author: author).save!

      expect(build_pin(author: author)).not_to be_valid
    end

    ["0", ""].each do |value|
      it "does not limit pins when the limit is #{value.inspect}" do
        set_limit(value)
        build_pin(author: author).save!

        expect(build_pin(author: author)).to be_valid
      end
    end

    it "rejects the third pin with a translated message when the limit is 2" do
      set_limit("2")
      2.times { build_pin(author: author).save! }
      pin = build_pin(author: author)

      I18n.with_locale(:en) { pin.valid? }

      expect(pin.errors[:base]).to eq [
        "Maximum number of pins per user is limited to 2. You have already reached this number."
      ]
    end

    it "lets a citizen pin at the limit be edited" do
      pin = build_pin(author: author).tap(&:save!)

      pin.description = "Bank im Schatten"

      expect(pin).to be_valid
    end

    it "does not limit pins set by the administration" do
      build_pin(author: author, created_by_staff: true).save!

      expect(build_pin(author: author, created_by_staff: true)).to be_valid
    end
  end

  describe "origin" do
    it "counts as citizen pin by default" do
      expect(build_pin.created_by_staff).to be false
    end

    it "splits pins by who set them" do
      staff_pin = build_pin(created_by_staff: true).tap(&:save!)
      citizen_pin = build_pin.tap(&:save!)

      expect(ProjektPointOfInterestPin.staff_created).to eq [staff_pin]
      expect(ProjektPointOfInterestPin.citizen_created).to eq [citizen_pin]
    end
  end
end

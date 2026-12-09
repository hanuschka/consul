require "rails_helper"

describe ProjektPhase, "participation restrictions" do
  let(:projekt) { create(:projekt) }

  def born_years_ago(years, plus_days: 0)
    (Time.zone.today - years.years + plus_days.days)
  end

  describe "age group" do
    let(:age_group) { create(:age_range, name: "14 bis 17 Jahre", min_age: 14, max_age: 17) }
    let(:phase) do
      create(:proposal_phase, projekt: projekt, active: true, user_status: "registered",
                               age_restriction: age_group)
    end

    it "asks the user to complete their account when no date of birth is stored" do
      user = create(:user, date_of_birth: nil)

      expect(phase.permission_problem(user)).to eq(:missing_user_data)
    end

    it "blocks a user who is 13 (one day before the 14th birthday)" do
      user = create(:user, date_of_birth: born_years_ago(14, plus_days: 1))

      expect(phase.permission_problem(user)).to eq(:only_specific_ages)
    end

    it "allows a user on their 14th birthday" do
      user = create(:user, date_of_birth: born_years_ago(14))

      expect(phase.permission_problem(user)).to be_nil
    end

    it "allows a user who is 17 (one day before the 18th birthday)" do
      user = create(:user, date_of_birth: born_years_ago(18, plus_days: 1))

      expect(phase.permission_problem(user)).to be_nil
    end

    it "blocks a user on their 18th birthday" do
      user = create(:user, date_of_birth: born_years_ago(18))

      expect(phase.permission_problem(user)).to eq(:only_specific_ages)
    end
  end

  describe "only residents" do
    let(:phase) do
      create(:proposal_phase, projekt: projekt, active: true, user_status: "registered",
                               geozone_restricted: "only_citizens")
    end

    def district(name = "Altstadt")
      create(:registered_address_district, name: name)
    end

    def uploaded_address(district: nil, plz: "12345")
      create(:registered_address, plz: plz, registered_address_district_id: district&.id)
    end

    def user_with_uploaded_address(address)
      create(:user, registered_address_id: address.id,
                    plz: address.registered_address_street.plz)
    end

    it "asks the user to complete their account when no postal code is stored" do
      user = create(:user, plz: nil)

      expect(phase.permission_problem(user)).to eq(:missing_user_data)
    end

    context "with uploaded addresses that carry districts" do
      it "allows a user who picked an address with a district from the list" do
        user = user_with_uploaded_address(uploaded_address(district: district))

        expect(phase.permission_problem(user)).to be_nil
      end

      it "blocks a user who typed their own address, even with a postal code of the city" do
        uploaded_address(district: district, plz: "12345")
        user = create(:user, plz: "12345")

        expect(phase.permission_problem(user)).to eq(:only_citizens)
      end

      it "still allows that typed-in user when the postal code is in a geozone list" do
        uploaded_address(district: district, plz: "12345")
        create(:geozone, name: "Innenstadt", postal_codes: "12345")
        user = create(:user, plz: "12345")

        expect(phase.permission_problem(user)).to be_nil
      end
    end

    context "with uploaded addresses without districts" do
      it "blocks a user who picked an address from the list when no geozone lists the postal code" do
        user = user_with_uploaded_address(uploaded_address(district: nil))

        expect(phase.permission_problem(user)).to eq(:only_citizens)
      end
    end

    context "with geozone postal-code lists only (older clients)" do
      before { create(:geozone, name: "Innenstadt", postal_codes: "12345, 12346") }

      it "allows a user whose postal code is in a geozone list" do
        user = create(:user, plz: "12346")

        expect(phase.permission_problem(user)).to be_nil
      end

      it "blocks a user whose postal code is outside the city" do
        user = create(:user, plz: "99999")

        expect(phase.permission_problem(user)).to eq(:only_citizens)
      end
    end
  end

  describe "specific districts" do
    let(:altstadt) { create(:registered_address_district, name: "Altstadt") }
    let(:nord) { create(:registered_address_district, name: "Nord") }
    let(:sued) { create(:registered_address_district, name: "Süd") }
    let(:phase) do
      create(:proposal_phase, projekt: projekt, active: true, user_status: "registered",
                               geozone_restricted: "only_geozones").tap do |phase|
        phase.registered_address_districts << [altstadt, nord]
      end
    end

    def user_living_in(district)
      address = create(:registered_address, registered_address_district_id: district.id)
      create(:user, registered_address_id: address.id,
                    plz: address.registered_address_street.plz)
    end

    it "allows a user whose uploaded address lies in one of the districts" do
      expect(phase.permission_problem(user_living_in(altstadt))).to be_nil
    end

    it "blocks a user whose uploaded address lies in another district" do
      expect(phase.permission_problem(user_living_in(sued))).to eq(:only_specific_geozones)
    end

    it "blocks a user who typed their own address and therefore has no district" do
      user = create(:user, plz: "12345")

      expect(phase.permission_problem(user)).to eq(:only_specific_geozones)
    end

    it "asks the user to complete their account when no postal code is stored" do
      user = create(:user, plz: nil)

      expect(phase.permission_problem(user)).to eq(:missing_user_data)
    end
  end

  describe "specific streets" do
    def uploaded_address_in(street_name)
      create(:registered_address, street_name: street_name, plz: "53721")
    end

    def street(name)
      RegisteredAddress::Street.find_or_create_by!(name: name, plz: "53721")
    end

    let(:phase) do
      create(:proposal_phase, projekt: projekt, active: true, user_status: "registered",
                               geozone_restricted: "only_streets").tap do |phase|
        phase.registered_address_streets << [street("Hauptstraße"), street("Bahnhofstraße")]
      end
    end

    def user_with(address)
      create(:user, registered_address_id: address.id,
                    plz: address.registered_address_street.plz)
    end

    it "allows a user whose uploaded address is on one of the streets" do
      user = user_with(uploaded_address_in("Hauptstraße"))

      expect(phase.permission_problem(user)).to be_nil
    end

    it "blocks a user whose uploaded address is on another street" do
      user = user_with(uploaded_address_in("Gartenstraße"))

      expect(phase.permission_problem(user)).to eq(:only_specific_streets)
    end

    it "blocks a user who typed a matching street by hand and asks them to update the account" do
      user = create(:user, plz: "53721", street_name: "Hauptstraße", street_number: "5")

      expect(phase.permission_problem(user)).to eq(:no_registered_address)
    end
  end

  describe "extended address groupings" do
    let(:phase) do
      create(:proposal_phase, projekt: projekt, active: true, user_status: "registered",
                               registered_address_grouping_restriction: "Wahlbezirk",
                               registered_address_grouping_restrictions: { "Wahlbezirk" => %w[101 102] })
    end

    def user_in_wahlbezirk(value)
      address = create(:registered_address, groupings: { "Wahlbezirk" => value })
      create(:user, registered_address_id: address.id,
                    plz: address.registered_address_street.plz)
    end

    it "allows a user whose uploaded address is in one of the selected values" do
      expect(phase.permission_problem(user_in_wahlbezirk("101"))).to be_nil
    end

    it "blocks a user whose uploaded address is in another value" do
      expect(phase.permission_problem(user_in_wahlbezirk("103")))
        .to eq(:only_specific_registered_address_groupings)
    end

    it "blocks a user who typed their own address and asks them to update the account" do
      user = create(:user, plz: "12345")

      expect(phase.permission_problem(user)).to eq(:no_registered_address)
    end
  end

  describe "individual groups" do
    let(:jugendrat) { create(:individual_group, name: "Jugendrat", kind: "hard") }
    let(:mitglied) { create(:individual_group_value, individual_group: jugendrat, name: "Mitglied") }
    let(:stellvertretung) do
      create(:individual_group_value, individual_group: jugendrat, name: "Stellvertretung")
    end
    let(:phase) do
      create(:proposal_phase, projekt: projekt, active: true, user_status: "registered").tap do |phase|
        phase.individual_group_values << [mitglied, stellvertretung]
      end
    end

    def user_in(*values)
      create(:user).tap { |user| values.each { |value| value.add_user(user) } }
    end

    it "allows a user assigned to one of the selected values" do
      expect(phase.permission_problem(user_in(mitglied))).to be_nil
    end

    it "blocks a user in no value of the group" do
      expect(phase.permission_problem(create(:user)))
        .to eq(:only_specific_individual_group_values)
    end

    it "blocks a user who only belongs to another group" do
      seniorenbeirat = create(:individual_group, name: "Seniorenbeirat", kind: "hard")
      other_value = create(:individual_group_value, individual_group: seniorenbeirat)

      expect(phase.permission_problem(user_in(other_value)))
        .to eq(:only_specific_individual_group_values)
    end
  end

  describe "guest phases" do
    let(:age_group) { create(:age_range, name: "14 bis 17 Jahre", min_age: 14, max_age: 17) }
    let(:phase) do
      create(:proposal_phase, projekt: projekt, active: true, user_status: "guest",
                               age_restriction: age_group, geozone_restricted: "only_citizens")
    end

    it "lets a guest take part although age and address are unknown" do
      guest = build(:user, guest: true)

      expect(phase.permission_problem(guest)).to be_nil
    end

    it "lets a logged-in user outside the age group and without a postal code take part" do
      user = create(:user, date_of_birth: Time.zone.today - 30.years, plz: nil)

      expect(phase.permission_problem(user)).to be_nil
    end
  end

  describe "combined restrictions" do
    let(:age_group) { create(:age_range, name: "14 bis 17 Jahre", min_age: 14, max_age: 17) }
    let(:phase) do
      create(:proposal_phase, projekt: projekt, active: true, user_status: "registered",
                               age_restriction: age_group, geozone_restricted: "only_citizens")
    end

    before { create(:geozone, name: "Innenstadt", postal_codes: "12345") }

    it "blocks a user in the age group who is not a resident" do
      user = create(:user, date_of_birth: Time.zone.today - 15.years, plz: "99999")

      expect(phase.permission_problem(user)).to eq(:only_citizens)
    end

    it "allows a user who meets both restrictions" do
      user = create(:user, date_of_birth: Time.zone.today - 15.years, plz: "12345")

      expect(phase.permission_problem(user)).to be_nil
    end
  end
end

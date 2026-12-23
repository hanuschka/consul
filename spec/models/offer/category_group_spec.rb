require "rails_helper"

describe Offer::CategoryGroup do
  let(:group) { create(:offer_category_group, name: "Ausstattung") }

  it "treats only the offer type and the social area as predefined" do
    expect(build(:offer_category_group, key: "offer_type")).to be_predefined
    expect(build(:offer_category_group, key: "social_area")).to be_predefined
    expect(build(:offer_category_group, key: "costs")).not_to be_predefined
    expect(build(:offer_category_group)).not_to be_predefined
  end

  it "lists as active only the groups that have values" do
    create(:offer_category, group: group)
    empty = create(:offer_category_group)

    expect(Offer::CategoryGroup.active).to include group
    expect(Offer::CategoryGroup.active).not_to include empty
  end

  it "falls back to a neutral icon" do
    expect(build(:offer_category_group, icon: "users").icon_name).to eq "users"
    expect(build(:offer_category_group).icon_name).to eq Offer::CategoryGroup::DEFAULT_ICON
  end

  it "deletes an unused group together with its values" do
    value = create(:offer_category, group: group)

    expect(group.destroy).to be_truthy
    expect(Offer::Category.exists?(value.id)).to be false
  end

  it "refuses to delete a group whose values are used by an offer" do
    value = create(:offer_category, group: group)
    create(:offer, categories: [value, create(:offer_category, :offer_type),
                                create(:offer_category, :social_area)])

    expect(group.destroy).to be false
    expect(group.errors[:base]).to eq [I18n.t("activerecord.errors.models.offer/category_group.in_use")]
    expect(group.reload.categories).to eq [value]
  end

  it "refuses a name another group already has, in any letter case" do
    create(:offer_category_group, name: "Ausstattung")

    duplicate = build(:offer_category_group, name: "ausstattung")

    expect(duplicate).not_to be_valid
    expect(duplicate.errors[:name]).to eq [I18n.t("errors.messages.taken")]
  end

  it "refuses the name of a fixed column of the CSV export" do
    Offers::CsvExport.reserved_headers.each do |header|
      group = build(:offer_category_group, name: header)

      expect(group).not_to be_valid
      expect(group.errors[:name])
        .to eq [I18n.t("activerecord.errors.models.offer/category_group.attributes.name.reserved_for_csv")]
    end
  end

  it "keeps its own name when saved again" do
    expect(group.update(name: "Ausstattung", required: true)).to be true
  end
end

require "rails_helper"
require Rails.root.join("db/migrate/20261222090128_create_offer_category_groups")
require Rails.root.join("db/migrate/20261222091650_make_offer_categories_kind_optional")
require Rails.root.join("db/migrate/20261222100440_remove_kind_from_offer_categories")

describe CreateOfferCategoryGroups do
  def run(migration, direction)
    ActiveRecord::Migration.suppress_messages { migration.new.migrate(direction) }
    [Offer::Category, Offer::CategoryGroup, Offer::CategoryGroup::Translation].each(&:reset_column_information)
  end

  def migrate(direction)
    migrations = [described_class, MakeOfferCategoriesKindOptional, RemoveKindFromOfferCategories]
    (direction == :down ? migrations.reverse : migrations).each { |migration| run(migration, direction) }
  end

  after { [Offer::Category, Offer::CategoryGroup, Offer::CategoryGroup::Translation].each(&:reset_column_information) }

  it "turns the five fixed kinds into groups and keeps every offer's values" do
    sport = create(:offer_category, :offer_type, name: "Sport")
    ramp = create(:offer_category, :accessibility, name: "Rampe")
    north = create(:offer_category, :social_area, name: "Nord")
    offer = create(:offer, categories: [sport, ramp, north])

    migrate(:down)
    migrate(:up)

    groups = Offer::CategoryGroup.all
    expect(groups.map(&:key)).to eq %w[offer_type target_group costs accessibility social_area]
    expect(groups.map(&:icon)).to eq %w[tag users euro-sign universal-access map-marker-alt]
    expect(groups.select(&:required).map(&:key)).to eq %w[offer_type social_area]
    expect(Globalize.with_locale(:de) { groups.map(&:name) })
      .to eq %w[Angebotsart Zielgruppe Kosten Zugänglichkeit Sozialraum]
    expect(Globalize.with_locale(:en) { groups.map(&:name) })
      .to eq ["Offer type", "Target group", "Costs", "Accessibility", "Social area"]

    expect([sport, ramp, north].map { |category| category.reload.group.key })
      .to eq %w[offer_type accessibility social_area]
    expect(offer.reload.categories).to match_array [sport, ramp, north]
    expect(offer).to be_valid
  end
end

class CreateOfferCategoryGroups < ActiveRecord::Migration[8.1]
  GROUPS = [
    { key: "offer_type", icon: "tag", required: true, de: "Angebotsart", en: "Offer type" },
    { key: "target_group", icon: "users", required: false, de: "Zielgruppe", en: "Target group" },
    { key: "costs", icon: "euro-sign", required: false, de: "Kosten", en: "Costs" },
    { key: "accessibility", icon: "universal-access", required: false,
      de: "Zugänglichkeit", en: "Accessibility" },
    { key: "social_area", icon: "map-marker-alt", required: true, de: "Sozialraum", en: "Social area" }
  ].freeze

  class MigrationGroup < ActiveRecord::Base
    self.table_name = "offer_category_groups"
  end

  class MigrationGroupTranslation < ActiveRecord::Base
    self.table_name = "offer_category_group_translations"
  end

  class MigrationCategory < ActiveRecord::Base
    self.table_name = "offer_categories"
  end

  def up
    create_table :offer_category_groups do |t|
      t.string :key
      t.string :icon
      t.boolean :required, null: false, default: false
      t.integer :given_order

      t.timestamps
    end

    add_index :offer_category_groups, :key, unique: true

    create_table :offer_category_group_translations do |t|
      t.bigint :offer_category_group_id, null: false
      t.string :locale, null: false
      t.string :name

      t.timestamps
    end

    add_index :offer_category_group_translations, :offer_category_group_id
    add_index :offer_category_group_translations, :locale

    add_reference :offer_categories, :offer_category_group, foreign_key: true

    [MigrationGroup, MigrationGroupTranslation, MigrationCategory].each(&:reset_column_information)

    GROUPS.each_with_index do |attributes, index|
      group = MigrationGroup.create!(key: attributes[:key], icon: attributes[:icon],
                                     required: attributes[:required], given_order: index + 1)

      %i[de en].each do |locale|
        MigrationGroupTranslation.create!(offer_category_group_id: group.id, locale: locale.to_s,
                                          name: attributes[locale])
      end

      MigrationCategory.where(kind: attributes[:key]).update_all(offer_category_group_id: group.id)
    end
  end

  def down
    remove_reference :offer_categories, :offer_category_group, foreign_key: true
    drop_table :offer_category_group_translations
    drop_table :offer_category_groups
  end
end

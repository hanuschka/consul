class RemoveKindFromOfferCategories < ActiveRecord::Migration[8.1]
  def up
    change_column_null :offer_categories, :offer_category_group_id, false
    remove_index :offer_categories, [:kind, :given_order]
    remove_column :offer_categories, :kind
  end

  def down
    add_column :offer_categories, :kind, :string
    execute <<~SQL.squish
      UPDATE offer_categories SET kind = offer_category_groups.key
      FROM offer_category_groups
      WHERE offer_category_groups.id = offer_categories.offer_category_group_id
    SQL
    add_index :offer_categories, [:kind, :given_order]
    change_column_null :offer_categories, :offer_category_group_id, true
  end
end

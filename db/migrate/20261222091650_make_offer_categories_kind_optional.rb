class MakeOfferCategoriesKindOptional < ActiveRecord::Migration[8.1]
  def change
    change_column_null :offer_categories, :kind, true
  end
end

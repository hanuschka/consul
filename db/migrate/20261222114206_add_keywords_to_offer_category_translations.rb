class AddKeywordsToOfferCategoryTranslations < ActiveRecord::Migration[8.1]
  def up
    add_column :offer_category_translations, :keywords, :text

    [Offer, Offer::Category, Offer::Category::Translation].each(&:reset_column_information)
    Offer.unscoped.preload(:translations, :provider).find_each(&:calculate_tsvector)
  end

  def down
    remove_column :offer_category_translations, :keywords
  end
end

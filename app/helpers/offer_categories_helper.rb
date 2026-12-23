module OfferCategoriesHelper
  def offer_category_group(key)
    @offer_category_groups_by_key ||= Offer::CategoryGroup.where.not(key: nil)
                                                          .includes(:translations)
                                                          .index_by(&:key)
    @offer_category_groups_by_key[key.to_s]
  end
end

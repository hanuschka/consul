class RebuildOfferSearchData < ActiveRecord::Migration[8.1]
  def up
    Offer.reset_column_information
    Offer.unscoped.preload(:translations, :provider).find_each(&:calculate_tsvector)
  end

  def down
  end
end

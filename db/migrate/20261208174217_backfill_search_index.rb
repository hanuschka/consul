class BackfillSearchIndex < ActiveRecord::Migration[7.2]
  def up
    Offer.reset_column_information
    SearchIndexBackfillJob.backfill(Offer, SearchIndexBackfillJob.preloads_by_model[Offer])

    SearchIndexBackfillJob.perform_later
  end

  def down
  end
end

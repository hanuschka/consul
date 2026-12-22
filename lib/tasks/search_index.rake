namespace :search_index do
  desc "Fills the search text and search vector of every record that has no search text yet"
  task backfill: :environment do
    SearchIndexBackfillJob.perform_now
  end
end

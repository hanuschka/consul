namespace :files do
  desc "Removes cached attachments which weren't deleted for some reason"
  task remove_old_cached_attachments: :environment do
    ActiveStorage::Blob.unattached
                       .where("active_storage_blobs.created_at <= ?", 1.day.ago)
                       .find_each(&:purge_later)
  end

  desc "Removes export files that are more than a day old"
  task remove_expired_exports: :environment do
    patterns = %w[tmp/csv_exports/*.csv tmp/*_comments_*.csv tmp/poll_question_*_answers_streets_*.csv]

    Dir.glob(patterns.map { |pattern| Rails.root.join(pattern).to_s }).each do |path|
      FileUtils.rm_f(path) if File.mtime(path) <= CsvJobs::UsersJob::EXPIRES_IN.ago
    end
  end
end

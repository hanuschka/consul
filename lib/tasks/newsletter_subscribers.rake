namespace :newsletter_subscribers do
  desc "Delete newsletter sign-ups that were not confirmed in time"
  task remove_expired: :environment do
    UnregisteredNewsletterSubscriber.expired.delete_all
  end
end

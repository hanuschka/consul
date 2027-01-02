namespace :contribution_drafts do
  desc "Remind the authors of saved drafts that the time for handing them in runs out"
  task send_reminders: :environment do
    ContributionDrafts::SendRemindersJob.perform_now
  end
end

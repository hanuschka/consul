# Use this file to easily define all of your cron jobs.
#
# It's helpful, but not entirely necessary to understand cron before proceeding.
# http://en.wikipedia.org/wiki/Cron

# Example:
#
set :output, { error: "log/cron_errors.log", standard: "log/cron.log" }
set :job_template, "/bin/bash -lc 'export EXECJS_RUNTIME=Disabled && :job'"

# Every instance shares one cron tick, so anything that talks to a service
# outside this box uses this template instead: it sleeps a random 0-15 minutes
# in bash, before Rails boots, so the fleet arrives spread out rather than all
# at once. Whenever escapes the % for crontab itself, so it is written plain.
staggered_job_template =
  "/bin/bash -lc 'export EXECJS_RUNTIME=Disabled && sleep $((RANDOM % 900)) && :job'"
#
# every 2.hours do
#   command "/usr/bin/some_great_command"
#   runner "MyModel.some_method"
#   rake "some:great:rake:task"
# end
#
# every 4.days do
#   runner "AnotherModel.prune_old_records"
# end

env "MAILTO", ""

# Learn more: http://github.com/javan/whenever

every 1.minute do
  command "date > ~/cron-test.txt"
end

every 1.day, at: "5:00 am" do
  rake "-s sitemap:refresh"
end

every 1.day, at: "3:30 am", roles: [:cron] do
  rake "-s municipal_plans:apply_due_archiving"
end

every 1.day, at: "8:00 am", roles: [:cron] do
  rake "-s offers:send_reminders"
end

every 2.hours do
  rake "-s stats:generate"
end

every 1.hour, roles: [:cron] do
  rake "-s projekt_phase_stats:refresh"
end

every 6.hours, roles: [:cron] do
  runner "AiUsageRecords::PushCurrentMonths.call", job_template: staggered_job_template
end

every 5.hours, roles: [:cron] do
  rake "-s ai_models:refresh", job_template: staggered_job_template
end

every 1.day, at: "3:30 am", roles: [:cron] do
  rake "-s similar_contributions:prune_abandoned_drafts"
end

every 1.day, at: "3:30 am", roles: [:cron] do
  rake "-s newsletter_subscribers:remove_expired"
end

# Temporally not send dashboard's notifications
# every 1.day, at: "7:00 am" do
#   rake "dashboards:send_notifications"
# end

every 1.day, at: "1:00 am", roles: [:cron] do
  rake "files:remove_old_cached_attachments"
end

every 1.hour, roles: [:cron] do
  rake "-s files:remove_expired_exports"
end

every 1.day, at: "3:00 am", roles: [:cron] do
  rake "votes:reset_hot_score"
end

every :reboot do
  # Number of workers must be kept in sync with capistrano's delayed_job_workers
  # command "cd #{@path} && RAILS_ENV=#{@environment} bin/delayed_job -n 2 restart"
end

# Budget phases change at any time of day, so the emails about a change follow within the hour.
every 1.hour, at: 0, roles: [:cron] do
  rake "budgets:process_preselected_investments"
end

every 1.hour, at: 10, roles: [:cron] do
  rake "budgets:send_deferred_selection_emails"
end

every 1.hour, at: 20, roles: [:cron] do
  rake "budgets:update_cached_current_phase"
end

every 1.day, at: "1:30 am", roles: [:cron] do
  rake "budgets:send_unselected_emails"
end

every 1.day, at: "2:30 am", roles: [:cron] do
  rake "projekt_phases:check_currentness_change"
end

every 1.day, at: "3:00 am", roles: [:cron] do
  rake "maintenance:reverify_users"
end

every 1.day, at: "3:30 am", roles: [:cron] do
  rake "deficiency_reports:archive_closed"
end

every 1.hour, roles: [:cron] do
  rake "deficiency_reports:management_reports"
end

every 1.day, at: "6:00 am", roles: [:cron] do
  rake "reminders:overdue_deficiency_reports"
  rake "reminders:not_assigned_deficiency_reports"
end

every 1.day, at: "2:00 pm", roles: [:cron] do
  runner "NotificationServices::NewCommentsDeficiencyReportsNotification.call"
end

every 1.day, at: "4:30 am", roles: [:cron] do
  rake "api_request_logs:cleanup"
end

every 1.day, at: "4:45 am", roles: [:cron] do
  rake "machine_translation:setting_cleanup"
  rake "machine_translation:chrome_cleanup"
end

every 1.day, at: "3:00 am", roles: [:cron] do
  runner "ProjektImports::PurgeOldImportsJob.perform_later"
end

# The only automatic path into the Brevo member segment: Brevo reports no segment joins or leaves,
# so this run is what picks them up. A no-op where the integration is not configured.
every 1.day, at: "4:00 am", roles: [:cron] do
  rake "brevo:sync_members"
end

every 1.day, at: "3:15 am", roles: [:cron] do
  runner "Whatsapp::PurgeOldMessagesJob.perform_later"
end

# Late enough in the morning to be a reasonable hour to receive a push, which
# the 3am maintenance slot is not.
every 1.day, at: "9:00 am", roles: [:cron] do
  runner "Whatsapp::NotifyPhaseDeadlineJob.perform_later"
end

# Afternoon rather than beside the morning deadline pushes, which also keeps two
# jobs off the same subscriber list: a projekt whose proposal phase closes on the
# day its vote opens would otherwise have both walking it at once.
every 1.day, at: "4:15 pm", roles: [:cron] do
  runner "Whatsapp::NotifyVotingPhaseJob.perform_later"
end

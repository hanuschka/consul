namespace :budgets do
  task process_preselected_investments: :environment do
    ApplicationLogger.new.info "Calculating preselected investments"
    Budget.process_preselected_investments
  end

  task update_cached_current_phase: :environment do
    ApplicationLogger.new.info "Updating current phase for budgets"
    Budget.update_cached_current_phase
  end

  task send_deferred_selection_emails: :environment do
    ApplicationLogger.new.info "Sending deferred selection emails"
    Budget.send_deferred_selection_emails
    Budget.send_unselected_emails(since: 1.hour.ago)
  end

  task send_unselected_emails: :environment do
    ApplicationLogger.new.info "Sending emails about proposals that were not selected"
    Budget.send_unselected_emails
  end
end

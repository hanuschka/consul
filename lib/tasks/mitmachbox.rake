namespace :mitmachbox do
  desc "Links existing Mitmachbox surveys to their Consul project by syncing every Mitmachbox phase: " \
       "ACTING_USER_ID=<admin user id> [DRY_RUN=1]"
  task link_projects: :environment do
    acting_user_id = ENV["ACTING_USER_ID"].presence || abort("ACTING_USER_ID is required")
    acting_user = User.find_by(id: acting_user_id)
    abort("User #{acting_user_id} is not an administrator") unless acting_user&.administrator?

    abort("Mitmachbox is not configured") unless Mitmachbox.configured?

    dry_run = ActiveModel::Type::Boolean.new.cast(ENV["DRY_RUN"]) || false
    linked = 0
    failed = 0

    ProjektPhase::MitmachboxPhase.where.not(mitmachbox_survey_id: [nil, ""]).find_each do |phase|
      label = "phase #{phase.id} survey #{phase.mitmachbox_survey_id}"

      if dry_run
        puts "#{label}: dry-run"
        next
      end

      result = Mitmachbox::SyncRemoteSurveyService.call(projekt_phase: phase, acting_user: acting_user)

      if result.success?
        linked += 1
        puts "#{label}: ok"
      else
        failed += 1
        puts "#{label}: error #{result.error.try(:api_code).presence || result.error.class.name}"
      end
    end

    puts "DRY RUN, nothing synced" if dry_run
    puts "linked #{linked}, failed #{failed}"
  end
end

namespace :mitmachbox do
  desc "Links existing Mitmachbox surveys to their Consul project by syncing title and project of every " \
       "Mitmachbox phase (run dates only with SYNC_DATES=1). Deploy the platform first, then run with " \
       "DRY_RUN=1 first: it reads every survey and shows what would change. " \
       "ACTING_USER_ID=<admin user id> [DRY_RUN=1] [SYNC_DATES=1]"
  task link_projects: :environment do
    acting_user_id = ENV["ACTING_USER_ID"].presence || abort("ACTING_USER_ID is required")
    acting_user = User.find_by(id: acting_user_id)
    abort("User #{acting_user_id} is not an administrator") unless acting_user&.administrator?

    abort("Mitmachbox is not configured") unless Mitmachbox.configured?

    boolean = ActiveModel::Type::Boolean.new
    dry_run = boolean.cast(ENV["DRY_RUN"]) || false
    sync_dates = boolean.cast(ENV["SYNC_DATES"]) || false
    client = Mitmachbox::Client.new(acting_user: acting_user) if dry_run
    error_code = ->(error) { error.try(:api_code).presence || error.class.name }
    succeeded = 0
    failed = 0

    # What a dry run says about one survey: its state and dates, with
    # SYNC_DATES=1 the dates the sync would send and whether they would close
    # an open survey (end in the past) or open a published draft (start today
    # or earlier).
    dry_run_line = lambda do |survey, phase|
      today = Date.current
      proposed = Mitmachbox::SurveyAttributes.new(phase).schedule
      dates = %w[starts_on ends_on].map do |key|
        current = survey[key].presence || "-"
        sync_dates ? "#{key}=#{current}→#{proposed[key.to_sym] || "-"}" : "#{key}=#{current}"
      end
      line = "dry-run state=#{survey["state"]} #{dates.join(" ")}"
      return line unless sync_dates

      starts_on, ends_on = proposed.values_at(:starts_on, :ends_on).map { |date| date && Date.iso8601(date) }
      if survey["state"] == "open" && ends_on && ends_on < today
        line += " will close"
      elsif survey["state"] == "draft" && survey["current_version_id"].present? && starts_on && starts_on <= today
        line += " will open"
      end
      line
    end

    ProjektPhase::MitmachboxPhase.where.not(mitmachbox_survey_id: [nil, ""]).find_each do |phase|
      label = "phase #{phase.id} survey #{phase.mitmachbox_survey_id}"

      if dry_run
        begin
          survey = client.surveys.find(phase.mitmachbox_survey_id)
          succeeded += 1
          puts "#{label}: #{dry_run_line.call(survey, phase)}"
        rescue Mitmachbox::Error => e
          failed += 1
          puts "#{label}: error #{error_code.call(e)}"
        end
        next
      end

      result = Mitmachbox::SyncRemoteSurveyService.call(projekt_phase: phase, acting_user: acting_user,
                                                        include_schedule: sync_dates)

      if result.success? && result.note == :foreign_project
        # The platform refused the write: the survey stays in another project
        # and nothing was synced.
        failed += 1
        puts "#{label}: error foreign_project"
      elsif result.success?
        succeeded += 1
        puts "#{label}: ok"
      else
        failed += 1
        puts "#{label}: error #{error_code.call(result.error)}"
      end
    end

    if dry_run
      puts "DRY RUN, nothing synced"
      puts "checked #{succeeded}, failed #{failed}"
    else
      puts "linked #{succeeded}, failed #{failed}"
    end
  end
end

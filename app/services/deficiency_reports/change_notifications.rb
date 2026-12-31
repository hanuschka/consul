module DeficiencyReports
  # Who is told by email when staff change a report. Forms name the same people before saving, so the
  # recipients and the sending stay together here.
  class ChangeNotifications
    def initialize(deficiency_report, changed_by:)
      @deficiency_report = deficiency_report
      @changed_by = changed_by
    end

    def deliver_status_change
      DeficiencyReportMailer.notify_author_about_status_change(@deficiency_report).deliver_later
      deliver_to_watchers

      if feedback_form_link_with?(@deficiency_report.status)
        DeficiencyReportMailer.send_feedback_form_link(@deficiency_report).deliver_later(wait: 24.hours)
      end
    end

    def deliver_new_responsible
      responsible = @deficiency_report.responsible

      if group_address(responsible).present?
        DeficiencyReportMailer.notify_default_officer_group_email(@deficiency_report).deliver_later
      end

      officers = officers_mailed_for(responsible)
      officers.each do |officer|
        DeficiencyReportMailer.notify_officer(@deficiency_report, officer).deliver_later
      end

      deliver_to_watchers(except: officers.filter_map(&:user))
    end

    # Everyone following this Anliegen except whoever caused the change: mailing somebody about their
    # own edit is noise. The responsible officers are left out too when they already receive the
    # assignment mail for the same event.
    def deliver_to_watchers(except: [])
      watchers(except: except).each do |user|
        DeficiencyReportMailer.notify_watcher_about_change(@deficiency_report, user).deliver_later
      end
    end

    def status_change_recipients
      [@deficiency_report.author, *watchers].select { |user| user&.email.present? }.map(&:name).uniq
    end

    def new_responsible_recipients(responsible)
      officers = officers_mailed_for(responsible).select { |officer| officer.user&.email.present? }
      address = group_address(responsible)
      group = "#{responsible.name} (#{address})" if address.present?
      others = watchers(except: officers.map(&:user)).select { |user| user.email.present? }

      [group, *officers.map(&:name), *others.map(&:name)].compact.uniq
    end

    def feedback_form_link_with?(status)
      Setting["deficiency_reports.send_feedback_form_link"].present? &&
        status.present? && status.archive_reports?
    end

    private

      def watchers(except: [])
        @watchers ||= @deficiency_report.watchers.to_a
        @watchers - [@changed_by, *except]
      end

      def group_address(responsible)
        responsible.default_email if responsible.is_a?(DeficiencyReport::OfficerGroup)
      end

      def officers_mailed_for(responsible)
        return [] unless @deficiency_report.email_officers_individually?(responsible)

        @deficiency_report.responsible_officers(responsible).to_a
      end
  end
end

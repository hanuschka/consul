# The values of a report that can be changed in the list of reports, and what can be chosen for them.
module Adm::DeficiencyReportValuesHelper
  # Whether the instance offers a value at all, as on the report page.
  def deficiency_report_value_editable?(part)
    case part.to_s
    when "status" then DeficiencyReport::Status.exists?
    when "responsible"
      DeficiencyReport::OfficerGroup.exists? || deficiency_report_assignable_officers.exists?
    when "intake_channel" then deficiency_report_intake_channel_selectable?
    else true
    end
  end

  def deficiency_report_intake_channel_selectable?
    Setting["deficiency_reports.intake_channel_required_for_on_behalf_of"].present? &&
      DeficiencyReport::IntakeChannel.exists?
  end

  # A form can be older than the lists it offers, and a value that is gone must not be saved.
  def deficiency_report_choices_offered?(deficiency_report, values)
    values.to_h.all? do |name, value|
      value.blank? || deficiency_report_choice_offered?(deficiency_report, name.to_sym, value)
    end
  end

  def deficiency_report_status_choices(deficiency_report)
    notifications = deficiency_report_notifications(deficiency_report)
    recipients = notifications.status_change_recipients
    none = t("adm.deficiency_reports.deficiency_reports.administer.no_status")

    [nil, *DeficiencyReport::Status.all].map do |status|
      hint = deficiency_report_mail_hint(recipients) unless status == deficiency_report.status
      if hint && deficiency_report.author.email.present? && notifications.feedback_form_link_with?(status)
        hint += " #{t("adm.deficiency_reports.deficiency_report_values.edit.feedback_form_hint",
                      name: deficiency_report.author.name)}"
      end

      list_dialog_choice(status&.title || none, status&.id, record: status, hint: hint)
    end
  end

  def deficiency_report_category_choices
    DeficiencyReport::Category.all.map do |category|
      list_dialog_choice(category.name, category.id, record: category)
    end
  end

  # Every subcategory with its category, adm--subcategory-cascade shows those of the chosen one.
  def deficiency_report_subcategory_choices
    none = t("adm.deficiency_reports.deficiency_reports.form_fields.placeholders.subcategory")
    subcategories = DeficiencyReport::Subcategory.all.map do |subcategory|
      list_dialog_choice(subcategory.name, subcategory.id,
                         data: { category_id: subcategory.deficiency_report_category_id,
                                 "adm--subcategory-cascade-target": "choice" })
    end

    [list_dialog_choice(none, nil), *subcategories]
  end

  def deficiency_report_intake_channel_choices
    none = t("adm.deficiency_reports.deficiency_report_values.edit.no_intake_channel")

    [list_dialog_choice(none, nil),
     *DeficiencyReport::IntakeChannel.all.map { |channel| list_dialog_choice(channel.name, channel.id) }]
  end

  def deficiency_report_responsible_choices(deficiency_report)
    notifications = deficiency_report_notifications(deficiency_report)
    choice = lambda do |responsible|
      name = responsible&.name || t("adm.deficiency_reports.deficiency_report_values.edit.no_responsible")
      unless responsible == deficiency_report.responsible
        hint = deficiency_report_mail_hint(notifications.new_responsible_recipients(responsible))
      end

      list_dialog_choice(name, deficiency_report_responsible_value(responsible), hint: hint)
    end

    groups = deficiency_report_responsibles(deficiency_report)

    { nil => [choice.call(nil)] }.merge(groups.transform_values { |group| group.map(&choice) })
  end

  def deficiency_report_responsible_value(responsible)
    responsible ? "#{responsible.class.name.demodulize}:#{responsible.id}" : ""
  end

  private

    def deficiency_report_choice_offered?(deficiency_report, name, value)
      case name
      when :deficiency_report_status_id then DeficiencyReport::Status.exists?(id: value)
      when :deficiency_report_category_id then DeficiencyReport::Category.exists?(id: value)
      when :deficiency_report_subcategory_id then DeficiencyReport::Subcategory.exists?(id: value)
      when :deficiency_report_intake_channel_id then DeficiencyReport::IntakeChannel.exists?(id: value)
      when :responsible
        deficiency_report_responsibles(deficiency_report).values.flatten
          .any? { |responsible| deficiency_report_responsible_value(responsible) == value }
      end
    end

    def deficiency_report_responsibles(deficiency_report)
      {
        t("adm.deficiency_reports.deficiency_reports.administer.officer_groups") =>
          DeficiencyReport::OfficerGroup.includes(officers: :user).order(:name).to_a,
        t("adm.deficiency_reports.deficiency_reports.administer.officers") =>
          deficiency_report_assignable_officers(deficiency_report.responsible).includes(:user).to_a
      }.compact_blank
    end

    def deficiency_report_notifications(deficiency_report)
      DeficiencyReports::ChangeNotifications.new(deficiency_report, changed_by: current_user)
    end

    def deficiency_report_mail_hint(recipients)
      return t("adm.deficiency_reports.deficiency_report_values.edit.no_email_hint") if recipients.empty?

      # The German locale would put a comma in front of the last name.
      names = recipients.to_sentence(last_word_connector: t("support.array.two_words_connector"))
      t("adm.deficiency_reports.deficiency_report_values.edit.email_hint", names: names)
    end
end

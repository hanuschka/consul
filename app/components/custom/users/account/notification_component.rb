# frozen_string_literal: true

# A notification as a row of the card on "Mein Konto": the title as the way to it, two
# lines of its text at most, a symbol for what it is about with the kind and when, and a
# button of one symbol that marks it as read (in the view of the read ones: as unread).
class Users::Account::NotificationComponent < ApplicationComponent
  ICONS = {
    "Comment" => "comment",
    "Poll" => "check-square",
    "Proposal" => "lightbulb",
    "ProposalNotification" => "lightbulb",
    "Debate" => "comments",
    "Topic" => "comments",
    "Budget::Investment" => "coins",
    "DeficiencyReport" => "exclamation-triangle",
    "ProjektEvent" => "calendar-alt",
    "ProjektLivestream" => "video",
    "DirectMessage" => "envelope"
  }.freeze
  DEFAULT_ICON = "bell"
  # Named by what they are ...
  NAMED_BY_MODEL = %w[Proposal Debate Budget::Investment Poll ProjektEvent ProjektLivestream
                      ProjektNotification Topic Comment Projekt].freeze
  # ... and the phases by the title the project gave them.
  NAMED_BY_TITLE = %w[ProjektPhase::ArgumentPhase ProjektPhase::QuestionPhase
                      ProjektPhase::MilestonePhase].freeze

  attr_reader :notification

  def initialize(notification:)
    @notification = notification
  end

  def notifiable
    notification.notifiable
  end

  # A hidden or deleted thing leaves a row that only says so.
  def available?
    notifiable.try(:notifiable_available?).present?
  end

  def type
    notifiable.class.name
  end

  def icon
    ICONS.fetch(type, DEFAULT_ICON)
  end

  def kind
    if type == "ProposalNotification"
      t("custom.account.notifications.kind.proposal_notification")
    elsif type == "DeficiencyReport"
      t("custom.account.notifications.kind.new_report", model: notifiable.class.model_name.human)
    elsif notifiable.is_a?(Comment) && notifiable.parent.present?
      t("custom.account.notifications.kind.comment_reply")
    elsif NAMED_BY_MODEL.include?(type)
      notifiable.class.model_name.human
    elsif NAMED_BY_TITLE.include?(type)
      notifiable.title
    end
  end

  def title
    notification.notifiable_title
  end

  # Plain text: the row shows two lines of it.
  def body
    strip_tags(notification.notifiable_body.to_s).squish
  end

  # Today as a distance, yesterday with the time, before that the day.
  def time_text
    at = notification.timestamp
    now = Time.current
    seconds = now - at

    if seconds < 1.minute
      t("custom.account.notifications.time.now")
    elsif seconds < 1.hour
      t("custom.account.notifications.time.minutes", count: (seconds / 1.minute).floor)
    elsif at.to_date == now.to_date
      t("custom.account.notifications.time.hours", count: (seconds / 1.hour).floor)
    elsif at.to_date == now.to_date - 1
      t("custom.account.notifications.time.yesterday", time: l(at, format: "%H:%M"))
    elsif at.year == now.year
      l(at.to_date, format: t("custom.account.notifications.time.day"))
    else
      l(at.to_date, format: t("custom.account.notifications.time.day_with_year"))
    end
  end

  def mark_path
    notification.unread? ? mark_as_read_notification_path(notification) : mark_as_unread_notification_path(notification)
  end

  def mark_text
    t("custom.account.notifications.#{notification.unread? ? "mark_read" : "mark_unread"}")
  end

  def mark_label
    key = notification.unread? ? "mark_read_label" : "mark_unread_label"
    name = available? ? title : t("notifications.notification.notifiable_hidden")

    t("custom.account.notifications.#{key}", title: name)
  end
end

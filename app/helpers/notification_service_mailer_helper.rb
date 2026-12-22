module NotificationServiceMailerHelper
  def notification_service_mailer_unsubscribe_block(action_name, projekt_phase: nil)
    if action_name == "new_proposal_notification"
      content_tag :p, style: "font-family: 'Open Sans','Helvetica Neue',arial,sans-serif; margin: 0;padding: 0;line-height: 1.5em;color: #222; font-size: 14px; margin-top: 12px;" do
        unsubscribe_from_new_proposal_notification
      end
    elsif projekt_phase.present?
      content_tag :p, style: "font-family: 'Open Sans','Helvetica Neue',arial,sans-serif; margin: 0;padding: 0;line-height: 1.5em;color: #222; font-size: 14px; margin-top: 12px;" do
        unsubscribe_from_staff_notifications
      end
    end
  end

  def css_for_mailer_quote
    "border-left: 2px solid #DEE0E3;font-style: italic;margin-left: 20px;padding:0px 10px;"
  end

  private

    def unsubscribe_from_new_proposal_notification
      t("custom.notification_service_mailers.new_proposal_notification.unsubscribe_html", url: proposal_url(@proposal))
    end

    # Mails about a phase that carry no key of the account are the ones staff get by
    # the switches of their account, so the way out is those switches.
    def unsubscribe_from_staff_notifications
      t("custom.notification_service_mailers.shared.unsubscribe_html", url: account_url(view: "settings"))
    end
end

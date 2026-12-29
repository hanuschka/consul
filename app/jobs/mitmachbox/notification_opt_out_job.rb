# Switches the platform's alert mails and weekly report off for a Consul user
# whose Administrator record was destroyed, so a former admin stops getting box
# mails. The platform knows the admin by X-Acting-External-Id (the user id), so
# a user deleted in the meantime is still found by the id alone. A user who is
# an administrator again by the time the job runs keeps the switches.
#
# A platform error is reported and not raised again: a retry would not run
# before the next mail anyway, and the mail carries an unsubscribe link.
class Mitmachbox::NotificationOptOutJob < ApplicationJob
  queue_as :default

  FormerAdmin = Struct.new(:id, :name, :email)

  def perform(user_id)
    return unless ::Mitmachbox.configured?

    user = User.with_hidden.find_by(id: user_id)
    return if user&.administrator?

    acting_user = user || FormerAdmin.new(user_id, nil, nil)
    ::Mitmachbox::Client.new(acting_user: acting_user)
                        .notification_settings.update(alert_emails: false, weekly_report: false)
  rescue ::Mitmachbox::Error => e
    ::Mitmachbox::ErrorReporter.report_exception(e, context: "notification_opt_out")
  end
end

# The acting Consul admin's own mail switches on the platform. Both calls send
# the acting headers: the platform reads the admin from X-Acting-External-Id.
class Mitmachbox::Resources::NotificationSettings < Mitmachbox::Resources::Base
  # { "alert_emails" => bool, "weekly_report" => bool, "email" => String }
  def find
    client.get("/membership", acting: true)
  end

  # A switch left nil is not sent; false is.
  def update(alert_emails: nil, weekly_report: nil)
    client.patch("/membership", body: { alert_emails: alert_emails, weekly_report: weekly_report }.compact)
  end
end

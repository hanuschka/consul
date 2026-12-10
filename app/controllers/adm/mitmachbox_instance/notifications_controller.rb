# The admin's own switches for the platform's alert mails and weekly report,
# written with PATCH /membership as the acting Consul admin. The form is on
# /account (card Mitmachbox-Benachrichtigungen), so every answer returns there.
# A switch that is not sent stays as it is on the platform.
module Adm
  module MitmachboxInstance
    class NotificationsController < BaseController
      def update
        mitmachbox_client.notification_settings.update(
          alert_emails: switch_param(:alert_emails),
          weekly_report: switch_param(:weekly_report)
        )

        redirect_to account_path, notice: t("adm.mitmachbox_instance.notifications.saved")
      end

      private

        def switch_param(name)
          ActiveModel::Type::Boolean.new.cast(params[name].presence)
        end

        def mitmachbox_instance_error_redirect_path
          account_path
        end
    end
  end
end

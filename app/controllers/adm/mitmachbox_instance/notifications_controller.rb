# The admin's own switches for the platform's alert mails and weekly report,
# written with PATCH /membership as the acting Consul admin. A switch that is
# not sent stays as it is on the platform.
module Adm
  module MitmachboxInstance
    class NotificationsController < BaseController
      def update
        mitmachbox_client.notification_settings.update(
          alert_emails: switch_param(:alert_emails),
          weekly_report: switch_param(:weekly_report)
        )

        redirect_to adm_mitmachbox_alerts_path, notice: t("adm.mitmachbox_instance.notifications.saved")
      end

      private

        def switch_param(name)
          ActiveModel::Type::Boolean.new.cast(params[name].presence)
        end

        def mitmachbox_instance_error_redirect_path
          adm_mitmachbox_alerts_path
        end
    end
  end
end

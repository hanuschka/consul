# Tab Hinweise: the open alerts of the organisation (first page, as the
# platform orders them) and the admin's own mail switches. Each is its own
# section: one failing read leaves the other on the page.
module Adm
  module MitmachboxInstance
    class AlertsController < BaseController
      ALERTS_PER_PAGE = 50

      def show
        @alerts = section_data do
          list_of(hash_of(mitmachbox_client.alerts.list(page: 1, per_page: ALERTS_PER_PAGE))["data"])
        end
        @notification_settings = section_data { hash_of(mitmachbox_client.notification_settings.find) }
      end
    end
  end
end

# Page Hinweise: the open alerts of the organisation (first page, as the
# platform orders them). The admin's own mail switches are on /account.
module Adm
  module MitmachboxInstance
    class AlertsController < BaseController
      ALERTS_PER_PAGE = 50

      def show
        @alerts = section_data do
          list_of(hash_of(mitmachbox_client.alerts.list(page: 1, per_page: ALERTS_PER_PAGE))["data"])
        end
      end
    end
  end
end

# Tab Druckaufträge: every print order of the organisation that the platform
# shows this instance (first page, newest first), read only. Ordering stays in
# the Tafel tab of a phase.
module Adm
  module MitmachboxInstance
    class PrintOrdersController < BaseController
      def show
        @orders = section_data { list_of(hash_of(mitmachbox_client.print_orders.list_all(page: 1))["data"]) }
      end

      private

        def mitmachbox_instance_error_redirect_path
          adm_mitmachbox_print_orders_path
        end
    end
  end
end

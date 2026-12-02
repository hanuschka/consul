# Page Druckaufträge: every print order of the organisation that the platform
# shows this instance, newest first, a page at a time, with three figures
# (open, ordered this year, net sum this year), read only. Ordering stays in
# the Tafel tab of a phase, which the project of an order leads to.
module Adm
  module MitmachboxInstance
    class PrintOrdersController < BaseController
      STATUSES = Adm::MitmachboxInstanceHelper::MITMACHBOX_PRINT_ORDER_STATUSES

      def show
        @status = params[:status].presence_in(STATUSES)
        @page = page_param
        loaded = section_data { hash_of(mitmachbox_client.print_orders.list_all(page: @page, status: @status)) }
        @orders = loaded && list_of(loaded["data"])
        @meta = hash_of(loaded && loaded["meta"])
        @summary = @meta["summary"].is_a?(Hash) ? @meta["summary"] : nil
        @survey_phases = survey_phases
      end

      private

        def page_param
          value = Integer(params[:page].to_s, 10, exception: false)
          value&.positive? ? value : 1
        end

        # The phase of each platform survey, by its id as the phase stores it.
        # Of two phases with the same survey the older one.
        def survey_phases
          ProjektPhase::MitmachboxPhase.where.not(mitmachbox_survey_id: [nil, ""]).order(id: :desc)
                                       .index_by { |phase| phase.mitmachbox_survey_id.to_s }
        end

        def mitmachbox_instance_error_redirect_path
          adm_mitmachbox_print_orders_path
        end
    end
  end
end

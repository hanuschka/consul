# The proposals ticked in the list of a budget, or everything its search and filters show.
module Adm::SelectedBudgetInvestments
  extend ActiveSupport::Concern

  private

    def selected_investments
      return @budget.investments.where(id: id_list(:investment_ids)) unless params[:all] == "1"

      BudgetInvestmentsQuery.call(@budget.investments.order(id: :desc), params)
    end

    # Only the rows on the screen, the selection may be much longer.
    def shown_investments
      @budget.investments.where(id: id_list(:shown_ids))
    end

    def id_list(key)
      params[key].to_s.split(",")
    end

    def flash_stream(message)
      turbo_stream.update("flash-messages", Kern::FlashComponent.new(flash: { notice: message })
                                                                .render_in(view_context))
    end
end

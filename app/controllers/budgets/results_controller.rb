module Budgets
  class ResultsController < ApplicationController
    before_action :load_budget

    authorize_resource :budget

    def show
      head :not_found, content_type: "text/html"
      # authorize! :read_results, @budget
      # @investments = Budget::Result.new(@budget, @heading).investments
      # @headings = @budget.headings.sort_by_name
    end

    private

      def load_budget
        @budget = Budget.find_by_slug_or_id(params[:budget_id]) || Budget.first
      end
  end
end

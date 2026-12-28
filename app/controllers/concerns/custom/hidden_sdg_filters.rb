# A filter link of the goal list that is switched off would narrow a page to
# nothing, with no chip left to undo it. Those goals drop out of the choice.
module HiddenSDGFilters
  extend ActiveSupport::Concern

  included do
    before_action :drop_hidden_sdg_filters, only: :index
  end

  private

    def drop_hidden_sdg_filters
      params.delete(:sdg_targets) if SDG.own_goals?
      return if params[:sdg_goals].blank?

      codes = params[:sdg_goals].to_s.split(",")
      hidden_codes = SDG::Goal.hidden.where(code: codes).pluck(:code).map(&:to_s)
      return if hidden_codes.empty?

      params[:sdg_goals] = (codes - hidden_codes).join(",").presence
    end
end

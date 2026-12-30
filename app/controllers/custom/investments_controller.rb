class InvestmentsController < ApplicationController
  include Search
  include RandomSeed
  include LandingPageResolvable

  before_action :check_investments_overview_enabled, only: :index
  before_action :set_random_seed, only: :index

  skip_authorization_check only: [:index]

  has_orders %w[random supports ballots ballot_line_weight newest], only: :index

  def index
    resolve_landing_page_from_slug

    @investments = Budget::Investment.all

    if @landing_page.present?
      @investments =
        @investments
          .joins(budget: { projekt_phase: :projekt })
          .where(projekts: { id: landing_page_scoped_projekt_ids })
    end

    @budgets = Budget.where(id: @investments.map(&:budget_id).uniq)

    set_status_filter_options

    filter_by_budget
    filter_by_status
    filter_by_searched

    @investment_coordinates = MapLocation.with_investment_associations.where(mappable: @investments).map(&:features_json_data)
    @investments = @investments.perform_sort_by(@current_order, session[:random_seed])
                               .preload(map_location: { card_image_attachment: :blob })
                               .page(params[:page]).per(12)
  end

  private

    def filter_by_budget
      return unless params[:budget_id].present?
      return unless @budgets.map(&:id).include?(params[:budget_id].to_i)

      @investments = @investments.where(budget_id: params[:budget_id])
    end

    def filter_by_status
      @investments = publicly_selected(@investments) if params[:status] == "selected"
      @investments = @investments.with_public_feasibility("unfeasible") if params[:status] == "unfeasible"
    end

    def publicly_selected(investments)
      investments.selected.where(budget_id: public_selection_budget_ids)
    end

    def public_selection_budget_ids
      @public_selection_budget_ids ||= @budgets.selection_public_ids
    end

    def filter_by_searched
      @investments = @investments.search(@search_terms) if @search_terms.present?
    end

    def set_status_filter_options
      @status_filter_options = []

      if publicly_selected(@investments).any?
        @status_filter_options << [t("budgets.investments.index.filters.selected"), "selected"]
      end

      if @investments.with_public_feasibility("unfeasible").any?
        @status_filter_options << [t("budgets.investments.index.filters.unfeasible"), "unfeasible"]
      end
    end

    def check_investments_overview_enabled
      raise FeatureFlags::FeatureDisabled, :investments_overview unless Setting["extended_feature.general.enable_investments_overview"].present?
    end
end

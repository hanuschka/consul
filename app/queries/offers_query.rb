class OffersQuery < ApplicationQuery
  def initialize(base_scope, params = {})
    @base_scope = base_scope
    @params = params
  end

  def call
    base_scope
      .then { |r| apply_keywords(r) }
      .then { |r| apply_categories(r) }
  end

  private

    attr_reader :base_scope, :params

    def apply_keywords(scope)
      return scope if params[:search].blank?

      scope.merge(Offer.search(params[:search]))
    end

    def apply_categories(scope)
      Offer::Category::KINDS.reduce(scope) do |result, kind|
        ids = Array(params[kind.to_sym]).map(&:to_i).select(&:positive?)
        next result if ids.empty?

        result.where(id: Offer::CategoryAssignment.where(offer_category_id: ids).select(:offer_id))
      end
    end
end

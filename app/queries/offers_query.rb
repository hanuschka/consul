class OffersQuery < ApplicationQuery
  # user: the signed-in account, needed only for "Meine Angebote" (my_posts_filter).
  def initialize(base_scope, params = {}, user = nil)
    @base_scope = base_scope
    @params = params
    @user = user
  end

  def call
    base_scope
      .then { |r| apply_keywords(r) }
      .then { |r| apply_categories(r) }
      .then { |r| apply_own(r) }
  end

  private

    attr_reader :base_scope, :params, :user

    def apply_keywords(scope)
      return scope if params[:search].blank?

      scope.merge(Offer.search(params[:search]))
    end

    def apply_own(scope)
      return scope if user.blank? || params[:my_posts_filter].to_s != "true"

      scope.where(id: Offer.own_for(user).select(:id))
    end

    def apply_categories(scope)
      Offer::CategoryGroup.all.reduce(scope) do |result, group|
        ids = Array(params[group.param_key.to_sym]).map(&:to_i).select(&:positive?)
        next result if ids.empty?

        result.where(id: Offer::CategoryAssignment.where(offer_category_id: ids).select(:offer_id))
      end
    end
end

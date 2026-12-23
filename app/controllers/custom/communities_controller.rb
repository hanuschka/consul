load Rails.root.join("app", "controllers", "communities_controller.rb")

class CommunitiesController < ApplicationController
  before_action :redirect_home_if_feature_disabled

  def show
    @communitable_resource = resolve_communitable
    raise ActionController::RoutingError, "Not Found" if @communitable_resource.blank?

    authenticate_user! if cannot?(:show, @community)
    authorize! :show, @community

    @resource = @communitable_resource

    if Setting.new_design_enabled?
      render :show_new
    else
      render :show
    end
  end

  private

  def redirect_home_if_feature_disabled
    redirect_to root_path if Setting["feature.community"].blank?
  end

  def resolve_communitable
    if current_user&.administrator?
      Proposal.with_hidden.find_by(community_id: @community.id) ||
        Budget::Investment.with_hidden.find_by(community_id: @community.id)
    else
      @community.communitable
    end
  end
end

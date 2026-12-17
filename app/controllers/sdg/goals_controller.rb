class SDG::GoalsController < ApplicationController
  include FeatureFlags
  feature_flag :sdg
  before_action :redirect_without_un_goals
  before_action :load_un_goal, only: :show
  load_and_authorize_resource find_by: :code, id_param: :code

  def index
    @goals = @goals.active.sorted
    @phases = SDG::Phase.accessible_by(current_ability).order(:kind)
    @header = WebSection.find_by!(name: "sdg").header
  end

  def show
  end

  def help
    @goals = @goals.active.sorted
  end

  private

    # These pages explain the UN goals only.
    def redirect_without_un_goals
      redirect_to root_path if SDG.own_goals?
    end

    # Own goals can be prepared in /adm before they are switched on.
    def load_un_goal
      @goal = SDG::Goal.active.find_by!(code: params[:code])
    end
end

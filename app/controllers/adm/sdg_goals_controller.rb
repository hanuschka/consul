module Adm
  # The sustainability goals a municipality maintains itself. The 17 UN goals are
  # seeded and not edited anywhere, so every action only reaches the own goals.
  class SDGGoalsController < Adm::BaseController
    before_action :set_goal, only: [:edit, :update, :destroy]

    def index
      authorize [:adm, :sdg_goal]
      @goals = policy_scope(::SDG::Goal, policy_scope_class: Adm::SDGGoalPolicy::Scope)
               .sorted
               .with_presentation
      @projekt_counts = ::SDG::Relation.where(related_sdg: @goals, relatable_type: "Projekt")
                                       .group(:related_sdg_id)
                                       .count
      @settings = {
        feature: Setting.find_by!(key: "feature.sdg"),
        active: Setting.find_by!(key: ::SDG::OWN_GOALS_SETTING),
        heading: Setting.find_by!(key: ::SDG::OWN_GOALS_HEADING_SETTING)
      }
      @breadcrumbs = breadcrumbs
    end

    def new
      @goal = ::SDG::Goal.new(own: true)
      authorize_goal

      @breadcrumbs = breadcrumbs(t(".title"))
    end

    def create
      @goal = ::SDG::Goal.new(goal_params.merge(own: true))
      authorize_goal

      if save_at_requested_position
        redirect_to adm_sdg_goals_path, notice: t(".success")
      else
        render_form(:new)
      end
    end

    def edit
      authorize_goal

      @breadcrumbs = breadcrumbs(t(".title"))
    end

    def update
      authorize_goal
      @goal.assign_attributes(goal_params)

      if save_at_requested_position
        redirect_to adm_sdg_goals_path, notice: t(".success")
      else
        render_form(:edit)
      end
    end

    def destroy
      authorize_goal

      @goal.destroy!
      redirect_to adm_sdg_goals_path, notice: t(".success"), status: :see_other
    end

    def reorder
      authorize [:adm, :sdg_goal], :update?

      ::SDG::Goal.order_records(params[:tree].map { |item| item[:id] })
      head :ok
    end

    private

      def set_goal
        @goal = ::SDG::Goal.own.find(params[:id])
      end

      def authorize_goal
        authorize @goal, policy_class: Adm::SDGGoalPolicy
      end

      def goal_params
        params.require(:sdg_goal).permit(:short_code, :own_title, :icon)
      end

      def save_at_requested_position
        ::SDG::Goal.transaction do
          @goal.save && (requested_position.blank? || @goal.move_to(requested_position))
        end
      end

      def requested_position
        params.dig(:sdg_goal, :position)
      end

      def render_form(action)
        @goal.discard_pending_icon
        @breadcrumbs = breadcrumbs(t("adm.sdg_goals.#{action}.title"))

        render action, status: :unprocessable_entity
      end

      def breadcrumbs(action_title = nil)
        list = { name: t("adm.menu.items.application_subitems.sdg_goals") }
        list[:url] = adm_sdg_goals_path if action_title

        [
          { name: t("adm.menu.items.application"), icon: "desktop_windows" },
          list,
          ({ name: action_title } if action_title)
        ].compact
      end
  end
end

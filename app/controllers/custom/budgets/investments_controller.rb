load Rails.root.join("app", "controllers", "budgets", "investments_controller.rb")

module Budgets
  class InvestmentsController < ApplicationController
    include GuestUsers
    include OnBehalfOfAccountLinking
    include ::SimilarContributionsCheck
    include ::PhaseSubmissionGuard
    include ::SavedDrafts

    respond_to :js, only: [:stats]

    # The core controller names this resource, so a nameless skip never matches
    # it and CanCan keeps loading the investment through the default scope --
    # which hides the citizen's own draft and turns both actions into a 404.
    skip_load_and_authorize_resource :investment,
                                     only: [:similar_contributions_status, :publish_draft,
                                            *::SavedDrafts::ACTIONS]
    skip_authorization_check only: [:similar_contributions_status, :publish_draft, *::SavedDrafts::ACTIONS]
    before_action :load_own_similarity_draft,
                  only: [:similar_contributions_status, :publish_draft]

    def new
      if @budget.projekt_phase.permission_problem(current_user, location: :new_button_component)
        redirect_to page_path(@budget.projekt.page.slug,
                              projekt_phase_id: @budget.projekt_phase.id,
                              anchor: "filter-subnav")
      end

      if @budget.projekt.present?
        resolve_landing_page_for_projekt(@budget.projekt)
      end
    end

    def create
      if submission_refused?(@budget.projekt_phase)
        return respond_with_refused_submission(@budget.projekt_phase)
      end

      @investment.author = current_user
      @investment.heading = @budget.heading

      return create_draft(@investment) if save_as_draft_requested?

      if @investment.invalid? || !link_on_behalf_of_account(@investment)
        return respond_with_invalid_investment
      end

      if similar_contributions_check_requested?(@budget.projekt_phase)
        return respond_with_invalid_investment if !start_similar_contributions_check(@investment)

        return respond_with_started_check
      end

      return respond_with_invalid_investment if !@investment.save

      publish_checked_investment

      respond_with_published_investment
    end

    def similar_contributions_status
      render json: similar_contributions_status_payload(@investment)
    end

    def publish_draft
      if submission_refused?(@budget.projekt_phase)
        return respond_with_refused_submission(@budget.projekt_phase)
      end

      if ai_drafted?(@investment)
        return redirect_to_ai_flow(generate_budget_investment_edit_draft_path(@investment))
      end

      if unchecked_saved_draft?(@investment)
        return redirect_to_ai_flow(edit_draft_budget_investment_path(@budget, @investment))
      end

      publish_checked_investment

      respond_with_published_investment
    end

    def update
      if @investment.update(investment_params)
        if @investment.author_id == current_user.id
          @investment.update_column(:edited_by_author_at, Time.current)
        end

        redirect_to budget_investment_path(@budget, @investment),
                    notice: t("flash.actions.update.budget_investment")
      else
        if @budget.projekt.present?
          resolve_landing_page_for_projekt(@budget.projekt)
        end

        render "edit"
      end
    end

    def flag
      flag = Flag.flag(current_user, @investment)
      Flags::NotifyModerationJob.perform_later(flag.id) if flag
      @investment.update!(ignored_flag_at: nil)

      redirect_to @investment
    end

    def unflag
      Flag.unflag(current_user, @investment)
      redirect_to @investment
    end

    def read_stats
      authorize! :read_stats, @investment
    end

    private

      # The draft default scope hides unpublished contributions, so the citizen's
      # own in-flight draft has to be looked up past it.
      def load_own_similarity_draft
        @investment = @budget.investments
          .unscope(where: :draft)
          .where(author: current_user)
          .find(params[:id])
      end

      def saved_draft
        @investment
      end

      def find_saved_draft
        @investment = @budget.investments.saved_drafts.where(author: current_user).find(params[:id])
      end

      # A draft stays in the budget it was started in.
      def saved_draft_params
        investment_params.except(:heading_id)
      end

      def publish_checked_investment
        ::UserResources::PublishService.call(@investment)
      end

      def respond_with_invalid_investment
        respond_to do |format|
          format.html { render_new_form }
          format.json do
            render json: similar_contributions_invalid_payload(@investment),
                   status: :unprocessable_entity
          end
        end
      end

      def respond_with_started_check
        respond_to do |format|
          format.html { render_new_form }
          format.json do
            render json: similar_contributions_check_started_payload(
              @investment,
              publish_url: publish_draft_budget_investment_path(@budget, @investment)
            )
          end
        end
      end

      def respond_with_published_investment
        respond_to do |format|
          format.html do
            redirect_to budget_investment_path(@budget, @investment),
                        notice: t("flash.actions.create.budget_investment")
          end

          format.json do
            flash[:notice] = t("flash.actions.create.budget_investment")

            render json: {
              status: "published",
              redirect_url: budget_investment_path(@budget, @investment)
            }
          end
        end
      end

      def render_new_form
        if @budget.projekt.present?
          resolve_landing_page_for_projekt(@budget.projekt)
        end

        render(@investment&.persisted? && @investment.saved_draft? ? :edit_draft : :new)
      end

      alias_method :publish_checked_resource, :publish_checked_investment
      alias_method :respond_with_invalid_resource, :respond_with_invalid_investment
      alias_method :respond_with_published_resource, :respond_with_published_investment

      def investment_params
        attributes = [:heading_id, :tag_list, :organization_name, :location, :on_behalf_of,
                      :on_behalf_of_company_name, :on_behalf_of_email, :video_url,
                      :related_sdg_list, :implementation_performer, :implementation_contribution, :user_cost_estimate,
                      :terms_of_service, :terms_data_storage, :terms_data_protection, :terms_general, :resource_terms,
                      :sentiment_id,
                      projekt_label_ids: [],
                      image_attributes: image_attributes,
                      documents_attributes: document_attributes,
                      map_location_attributes: map_location_attributes]
        params.require(:budget_investment).permit(attributes, translation_params(Budget::Investment))
      end

  end
end

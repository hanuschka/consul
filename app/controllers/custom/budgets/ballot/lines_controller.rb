load Rails.root.join("app", "controllers", "budgets", "ballot", "lines_controller.rb")

module Budgets
  module Ballot
    class LinesController < ApplicationController
      def create
        load_investment
        load_heading
        load_map
        set_filters

        @projekt_phase = @budget.projekt_phase

        if permission_problem.present?
          return
        end

        @ballot.add_investment(@investment, params[:line_weight])
      end

      def destroy
        @investment = @line.investment
        load_heading
        load_map
        set_filters

        @projekt_phase = @budget.projekt_phase

        if permission_problem.present? &&
            !@investment.permission_problem_keys_allowing_ballot_line_deletion.include?(permission_problem)
          return
        end

        @line.destroy!
        load_investments
      end

      private

        def load_ballot
          @ballot = Budget::Ballot.where(user: voter, budget: @budget).first_or_create!
        end

        # Everybody votes for themselves. Only staff who record the votes of this budget on site
        # name somebody else, the person in front of them.
        def voter
          return current_user unless recording_on_site?
          raise CanCan::AccessDenied unless records_votes_of_budget?

          User.find(params[:offline_user_id])
        end

        def recording_on_site?
          params[:offline_user_id].present?
        end

        def records_votes_of_budget?
          officing_manager = current_user.officing_manager

          officing_manager.present? && @budget.in?(officing_manager.balloting_budgets)
        end

        # Why the vote cannot change. It is asked once, before anything is written.
        def permission_problem
          return @permission_problem if defined?(@permission_problem)

          @permission_problem = recording_on_site? ? problem_on_site : problem_of_voter
        end

        # The officing desk opens under the same condition.
        def problem_on_site
          @budget.projekt_phase.permission_problem(@ballot.user, location: :officing)
        end

        # A person who is not verified yet may vote provisionally where the phase allows it.
        def problem_of_voter
          problem = @investment.reason_for_not_being_ballotable_by(current_user, @ballot)

          problem unless problem == :not_verified && @ballot.conditional?
        end

        def set_filters
          @valid_filters = @budget.investments_filters
          params[:filter] ||= @budget.default_investments_filter
          @current_filter = @valid_filters.include?(params[:filter]) ? params[:filter] : nil
        end
    end
  end
end

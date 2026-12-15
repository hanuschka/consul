load Rails.root.join("app", "components", "budgets", "investments", "ballot_component.rb")

class Budgets::Investments::BallotComponent < ApplicationComponent
  # Money or votes have run out: the only reasons a voter can lift alone, by taking a vote back.
  OUT_OF_RESOURCES = %i[not_enough_money not_enough_available_votes].freeze

  delegate :link_to_signin, :link_to_signup, :link_to_sms_signin, :link_to_verify_account,
           :link_to_enter_missing_user_data, :projekt_phase_feature?, to: :helpers

  # card: the look of the cards of a list (Resources::SupportComponent). The page of an
  # investment keeps its own. ballot is missing for visitors, who are led to the sign-in.
  def initialize(investment:, investment_ids:, ballot:,
                 top_level_active_projekts:, top_level_archived_projekts:, card: false)
    @card = card
    @investment = investment
    @investment_ids = investment_ids
    @ballot = ballot
    @top_level_active_projekts = top_level_active_projekts
    @top_level_archived_projekts = top_level_archived_projekts
    @projekt_phase = @investment.budget.projekt_phase
  end

  def card?
    @card
  end

  # What the shared area of a card needs to know to cast a vote for this investment. card
  # travels with the request, so the answer keeps the look of every card it redraws
  # (budgets/ballot/lines/_refresh_ballots.js.erb).
  def support_attributes
    {
      count: investment.total_ballot_votes,
      show_count: !projekt_phase_feature?(investment.projekt_phase, "resource.hide_ballots_count"),
      voted: voted?,
      button: investment.should_show_ballots?(controller_path: controller_path, current_user: current_user),
      disabled: blocked?,
      vote_url: budget_ballot_lines_path(investment_id: investment.id, **line_params),
      unvote_url: budget_ballot_line_path(id: investment.id, **line_params),
      unvote_method: :delete,
      button_text: t("custom.shared.cast_vote.offer"),
      words: :cast_vote,
      icon: nil,
      sign_in_url: (new_user_session_path unless current_user),
      form_id: (line_form_id if weight_choice?)
    }
  end

  # The price stands above the button: a vote spends it.
  def price
    investment.formatted_price if investment.should_show_price?
  end

  # What a vote for this investment takes from the ballot or, once given, gives back: its
  # price where money is spent, its votes everywhere else. The status of the ballot reads it
  # to show what a vote would leave before it is given (custom/ballot_status.js).
  def worth
    if investment.budget.voting_style == "knapsack"
      investment.price.to_i
    elsif investment.budget.distributed_voting? && voted?
      [ballot.lines.find_by(investment_id: investment.id)&.line_weight.to_i, 1].max
    else
      1
    end
  end

  # A budget whose voters hand out points asks for their number before the vote.
  def weight_choice?
    ballot.present? && ballot.budget.distributed_voting? && !voted? && !blocked? &&
      ballot.amount_available(investment.heading) > 0
  end

  def line_form_id
    dom_id(investment, :ballot_form)
  end

  def line_weight_field_id
    dom_id(investment, :line_weight)
  end

  # The button stays in sight, but a vote is out of reach: the words under it say why.
  def blocked?
    current_user.present? && !voted? && (notice? || spent_reason.present?)
  end

  # Why the button is out of reach once money or votes have run out, in the words of the status
  # of the ballot (Budgets::Ballot::StatusComponent). It takes the place of the note of the phase.
  def spent_reason
    return @spent_reason if defined?(@spent_reason)

    @spent_reason =
      case spent_reason_kind
      when :money
        t("custom.budgets.ballot_status.reason.money", amount: ballot.budget.formatted_amount(money_left))
      when :money_complete, :votes
        t("custom.budgets.ballot_status.reason.#{spent_reason_kind}")
      end
  end

  # The same in two or three words: a row of the list says it in its status line.
  def spent_reason_short
    t("custom.budgets.ballot_status.reason_short.#{spent_reason_kind}") if spent_reason_kind
  end

  def notice?
    notice_text.present?
  end

  # Why somebody cannot vote. Staff who enter votes for others see none, and neither does
  # a voter whose votes wait for verification.
  def notice_text
    return @notice_text if defined?(@notice_text)

    @notice_text =
      if staff_entering_votes? || ballot&.conditional?
        nil
      elsif reason.blank? || I18n.exists?(path_to_key)
        cannot_vote_text
      end
  end

  private

    def spent_reason_kind
      return @spent_reason_kind if defined?(@spent_reason_kind)

      @spent_reason_kind =
        if ballot.blank? || voted? || staff_entering_votes? || ballot.conditional? ||
            OUT_OF_RESOURCES.exclude?(reason)
          nil
        elsif reason == :not_enough_available_votes
          :votes
        elsif money_left.positive?
          :money
        else
          :money_complete
        end
    end

    def money_left
      @money_left ||= ballot.amount_available(investment.heading).to_i
    end

    def voted?
      ballot.present? && ballot.has_investment?(investment)
    end

    def staff_entering_votes?
      (current_user&.administrator? || current_user&.officing_manager?) &&
        controller_path.in?(["officing/budgets", "budgets/ballot/lines"])
    end

    def line_params
      {
        budget_id: investment.budget_id,
        investments_ids: investment_ids,
        offline_user_id: params[:offline_user_id],
        filter: params[:filter],
        projekt_phase_id: params[:projekt_phase_id],
        top_level_active_projekt_ids: (@top_level_active_projekts || []).pluck(:id),
        top_level_archived_projekt_ids: (@top_level_archived_projekts || []).pluck(:id),
        card: true
      }
    end

    def user
      if (current_user&.administrator? || current_user&.officing_manager?) &&
          controller_path.in?(["officing/budgets", "budgets/ballot/lines"]) &&
          params[:offline_user_id]
        User.find(params[:offline_user_id])
      else
        current_user
      end
    end

    def reason
      @reason ||= investment.reason_for_not_being_ballotable_by(user, ballot)
    end

    def line_weight_options_for_select
      raise :budget_not_distributed unless budget.distributed_voting?

      remaining_votes = ballot.amount_available(investment.heading)

      return 0 if remaining_votes < 1

      (1..remaining_votes).map { |i| [i, i] }
    end

    def cannot_vote_text
      return nil if voted? &&
        @investment.permission_problem_keys_allowing_ballot_line_deletion.include?(reason)

      if reason == :not_logged_in
        safe_join([sanitize(t(path_to_key, sign_in: link_to_signin, sign_up: link_to_signup)),
                   link_to_sms_signin(projekt_phase: @projekt_phase)].compact, " ")
      elsif reason.present?
        t(path_to_key,
          verify: link_to_verify_account,
          enter_missing_user_data:
            link_to_enter_missing_user_data(projekt_phase: @investment.budget.projekt_phase),
          city: Setting["org_name"],
          geozones: @investment.budget.projekt_phase.geozone_restrictions_formatted,
          registered_address_groupings: @investment.budget.projekt_phase.registered_address_grouping_restriction_formatted,
          age_restriction: @investment.budget.projekt_phase.age_restriction_formatted,
          restricted_streets: @investment.budget.projekt_phase.street_restrictions_formatted,
          individual_group_values: @investment.budget.projekt_phase.individual_group_value_restriction_formatted
         )
      end
    end

    def path_to_key
      "custom.projekt_phases.permission_problem.ballot_component.budget_phase.#{reason}"
    end
end

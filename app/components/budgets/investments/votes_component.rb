class Budgets::Investments::VotesComponent < ApplicationComponent
  attr_reader :investment, :investment_ids
  delegate :namespace, :current_user, :image_absolute_url, :link_to_verify_account, to: :helpers

  # card:   the look of the cards (Resources::SupportComponent), on the list and the detail page.
  # detail: the support of the detail page; its side column offers the sharing already.
  def initialize(investment, investment_ids: nil, card: false, detail: false)
    @investment = investment
    @investment_ids = investment_ids
    @card = card
    @detail = detail
  end

  def card?
    @card
  end

  def detail?
    @detail
  end

  # The ids of the cards currently on screen travel with the support and withdraw requests as
  # hidden fields, so the response can refresh all of them instead of only the clicked one:
  # crossing the phase's supports limit changes what every other card in the budget shows.
  # Same mechanism the ballot buttons use.
  #
  # Only phases that actually have a limit send them - the response has nothing to do with them
  # otherwise, and they would be a hidden field per card on every budget list. An empty hash
  # renders no hidden fields at all.
  def refresh_params
    return {} unless investment.budget.projekt_phase&.supports_limit_applies?

    { investments_ids: Array(investment_ids) }
  end

  def support_path
    case namespace
    when "management"
      management_budget_investment_votes_path(investment.budget, investment)
    else
      budget_investment_votes_path(investment.budget, investment)
    end
  end

  def remove_support_path
    vote = investment.votes_for.find_by!(voter: current_user)

    case namespace
    when "management"
      management_budget_investment_vote_path(investment.budget, investment, vote)
    else
      budget_investment_vote_path(investment.budget, investment, vote)
    end
  end

  # What the shared support area of a card needs to know about this investment. card travels
  # with the request, so the answer keeps the look (budgets/investments/votes/show.js.erb).
  def support_attributes
    voted = user_voted_for? ? true : false

    {
      count: investment.total_votes,
      voted: voted,
      button: voted || voting_allowed?,
      vote_url: support_path,
      unvote_url: (remove_support_path if voted),
      unvote_method: :delete,
      button_text: support_button_text,
      fields: refresh_params.merge(card: true).merge(detail? ? { detail: true } : {}),
      share: (detail? ? nil : { title: investment.title, url: budget_investment_url(investment.budget, investment) }),
      sign_in_url: (new_user_session_path unless current_user),
      form_id: (support_form_id if weight_choice?)
    }
  end

  def support_button_text
    investment.budget.projekt_phase&.support_button_text.presence || t("custom.proposals.proposal.support")
  end

  # A budget whose supporters hand out points asks for their number before the support.
  def weight_choice?
    investment.budget.distributed_voting? && current_user.present? && !user_voted_for?
  end

  def support_form_id
    dom_id(investment, :support_form)
  end

  def weight_field_id
    dom_id(investment, :vote_weight)
  end

  private

    def reason
      @reason ||= investment.reason_for_not_being_selectable_by(current_user)
    end

    def voting_allowed?
      reason != :not_voting_allowed
    end

    def user_voted_for?
      @user_voted_for = current_user&.voted_for?(investment) unless defined?(@user_voted_for)
      @user_voted_for
    end

    def display_support_alert?
      return false

      current_user &&
        !current_user.voted_in_group?(investment.group) &&
        investment.group.headings.count > investment.group.max_votable_headings
    end

    def confirm_vote_message
      t("budgets.investments.votes.confirm_group", count: investment.group.max_votable_headings)
    end

    def support_aria_label
      t("budgets.investments.votes.support_label", investment: investment.title)
    end

    def remove_support_aria_label
      t("budgets.investments.votes.remove_support_label", investment: investment.title)
    end

    def cannot_vote_text
      if reason.present? && !user_voted_for?
        t("votes.budget_investments.#{reason}",
          count: investment.group.max_votable_headings,
          verify_account: link_to_verify_account,
          supported_headings: (current_user && current_user.headings_voted_within_group(investment.group).map(&:name).sort.to_sentence))
      end
    end
end

class Ideas::VotesComponent < ApplicationComponent
  delegate :current_user, to: :helpers

  # card: the look of the cards of a list (Resources::SupportComponent). The
  # page of an idea keeps its own.
  def initialize(idea, card: false)
    @idea = idea
    @card = card
  end

  def card?
    @card
  end

  # The answer to a support replaces this area by its id (ideas/vote.js.erb);
  # card travels with the request, so the answer keeps the look.
  def support_attributes
    {
      html_id: dom_id(@idea, :support),
      count: @idea.cached_votes_up,
      needed: @idea.votes_needed_for_success,
      voted: current_user.present? && current_user.voted_up_for?(@idea),
      vote_url: vote_idea_path(@idea, value: "yes"),
      unvote_url: unvote_idea_path(@idea),
      button_text: t("ideas.support"),
      fields: { card: true },
      share: { title: @idea.title, url: idea_url(@idea) },
      sign_in_url: (new_user_session_path unless current_user)
    }
  end

  private

    def progress_bar_percentage(idea)
      case idea.cached_votes_up
      when 0 then 0
      when 1..idea.votes_needed_for_success then (idea.cached_votes_up.to_f * 100 / idea.votes_needed_for_success).floor
      else 100
      end
    end

    def supports_percentage(idea)
      percentage = (idea.cached_votes_up.to_f * 100 / idea.votes_needed_for_success)
      case percentage
      when 0 then "0%"
      when 0..0.1 then "0.1%"
      when 0.1..100 then number_to_percentage(percentage, strip_insignificant_zeros: true, precision: 1)
      else "100%"
      end
    end
end

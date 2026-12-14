class Ideas::VotesComponent < ApplicationComponent
  delegate :current_user, to: :helpers

  # The support of an idea, on its card and on its detail page (Resources::SupportComponent).
  # detail: the support of the detail page; its side column offers the sharing already.
  def initialize(idea, detail: false)
    @idea = idea
    @detail = detail
  end

  def detail?
    @detail
  end

  # The answer to a support replaces this area by its id (ideas/vote.js.erb); detail travels
  # with the request, so the answer keeps what the page offers.
  def support_attributes
    {
      html_id: dom_id(@idea, :support),
      count: @idea.cached_votes_up,
      needed: @idea.votes_needed_for_success,
      voted: current_user.present? && current_user.voted_up_for?(@idea),
      vote_url: vote_idea_path(@idea, value: "yes"),
      unvote_url: unvote_idea_path(@idea),
      button_text: t("ideas.support"),
      fields: (detail? ? { detail: true } : {}),
      share: (detail? ? nil : { title: @idea.title, url: idea_url(@idea) }),
      sign_in_url: (new_user_session_path unless current_user)
    }
  end

  def call
    render Resources::SupportComponent.new(**support_attributes)
  end
end

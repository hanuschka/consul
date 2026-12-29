class DeficiencyReports::VotesComponent < ApplicationComponent
  attr_reader :deficiency_report
  delegate :current_user, :user_signed_in?, :link_to_signin, :link_to_signup, to: :helpers

  # card: the look of the cards of a list (Resources::RatingComponent). The
  # page of a report keeps its own.
  def initialize(deficiency_report, card: false)
    @deficiency_report = deficiency_report
    @card = card
  end

  def card?
    @card
  end

  # The answer to a vote replaces what the holder of the card contains
  # (deficiency_reports/vote.js.erb); card travels with the request, so the
  # answer keeps the look.
  def rating_attributes
    {
      html_id: dom_id(deficiency_report, :rating),
      agree_count: deficiency_report.cached_votes_up,
      disagree_count: deficiency_report.cached_votes_down,
      choice: choice,
      agree_url: polymorphic_path(deficiency_report, action: :vote, value: "yes"),
      disagree_url: polymorphic_path(deficiency_report, action: :vote, value: "no"),
      fields: { card: true },
      sign_in_url: (new_user_session_path unless current_user)
    }
  end

  private

    def choice
      case current_user&.voted_as_when_voted_for(deficiency_report)
      when true then :agree
      when false then :disagree
      end
    end

    def can_vote?
      deficiency_report.votable_by?(current_user)
    end

    def cannot_vote_text
      return if can_vote?

      if !user_signed_in?
        sanitize(t("custom.users.login_to_vote", signin: link_to_signin, signup: link_to_signup))

      elsif current_user.organization?
        t("votes.organizations")

      else
        t("custom.votes.not_votable")

      end
    end
end

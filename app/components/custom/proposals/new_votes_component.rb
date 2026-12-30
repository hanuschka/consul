class Proposals::NewVotesComponent < ApplicationComponent
  delegate :user_signed_in?, :link_to_signin, :link_to_signup, :link_to_guest_signin, :link_to_sms_signin,
           :link_to_enter_missing_user_data, :link_to_verify_account, :projekt_feature?,
           :projekt_phase_feature?, to: :helpers

  attr_reader :proposal, :vote_url, :proposal_ids
  delegate :current_user, :link_to_verify_account, to: :helpers

  # counter: the wide button of a card without its way to share (the detail page, which
  #          offers sharing below the button)
  # Where the answer to a vote puts the new state: the holder of a card or of the detail
  # page, and the holders in the lists of similar entries of the form, which carry the name
  # of their surface in front (SimilarContributionsSupporting#votes_container_id).
  # No quotes around the end of the id: the views escape them on the way into the script.
  def self.holders_selector(proposal)
    id = "#{ActionView::RecordIdentifier.dom_id(proposal)}_votes"

    "##{id}, [id$=_#{id}]"
  end

  def initialize(proposal, voted: nil, vote_url: nil, show_share_popup: false, proposal_ids: nil,
                 counter: false)
    @proposal = proposal
    @counter = counter
    @proposal_phase = @proposal.projekt_phase
    @vote_url = vote_url
    @voted = voted
    @show_share_popup = show_share_popup
    @proposal_ids = proposal_ids
  end

  def vote_url
    @vote_url || vote_proposal_path(proposal, value: "yes", offline_user_id: params[:offline_user_id])
  end

  # The ids of the cards currently on screen travel with the support and withdraw requests as
  # hidden fields, so the response can refresh all of them instead of only the clicked one:
  # crossing the phase's supports limit changes what every other card in the phase shows.
  # An empty list renders no hidden fields at all.
  #
  # show_share_popup travels too, because the vote response re-renders this card without knowing
  # which page it came from, and the popup only belongs on list cards - the show page renders the
  # same component without it.
  def refresh_params
    fields = {}
    # Only phases that actually have a limit send the ids: the response has nothing to do with
    # them otherwise, and they would be a hidden field per card on every proposal list.
    fields[:proposals_ids] = Array(proposal_ids) if @proposal_phase&.supports_limit_applies?
    fields[:show_share_popup] = true if @show_share_popup
    # The detail page keeps its look the same way.
    fields[:counter] = true if @counter
    fields
  end

  def support_button_text
    @proposal_phase.support_button_text.presence ||
      t("proposals.proposal.support")
  end

  def supports_count
    I18n.t("custom.proposals.proposal.#{@proposal.projekt_phase.projekt.page.slug}.supports",
           count: proposal.total_votes,
           default: t("custom.proposals.proposal.default.supports", count: proposal.total_votes)
          )
  end

  # The cards of a list show the support as one wide button that carries the
  # count (Resources::SupportComponent). show_share_popup marks them: it travels with every vote response
  # (refresh_params), so the card keeps its look when the response redraws it.
  # Voting in favour and against is a rating (rating?).
  def counter?
    redesigned? && !up_and_down_voting?
  end

  # In favour and against on a card and on the detail page: two buttons of equal weight,
  # each with its count (Resources::RatingComponent).
  def rating?
    redesigned? && up_and_down_voting?
  end

  # The cards of the lists, the detail page and the list of similar entries in the form.
  # Without either flag the look before the redesign stays (proposals/_votes).
  def redesigned?
    (@show_share_popup || @counter) ? true : false
  end

  def voting_allowed?
    projekt_phase_feature?(proposal.projekt_phase, "resource.allow_voting")
  end

  def up_and_down_voting?
    projekt_phase_feature?(proposal.projekt_phase, "resource.enable_up_and_down_voting")
  end

  def quorum?
    projekt_phase_feature?(proposal.projekt_phase, "resource.quorum_for_proposals")
  end

  def votes_needed
    proposal.custom_votes_needed_for_success
  end

  def counter_button_text
    @proposal_phase.support_button_text.presence || t("custom.proposals.proposal.support")
  end

  # What the shared support area of a card needs to know about this proposal.
  def support_attributes
    {
      count: proposal.total_votes,
      voted: voted?,
      button: voting_allowed?,
      vote_url: vote_url,
      unvote_url: unvote_proposal_url(proposal, offline_user_id: params[:offline_user_id]),
      button_text: counter_button_text,
      undo_text: t("custom.proposals.proposal.unsupport"),
      fields: refresh_params,
      words: (:objection if @proposal_phase&.projekt&.page&.slug == "themenwahl-2025"),
      needed: (votes_needed if quorum?),
      goal_hint: t("proposals.proposal.reason_for_supports_necessary"),
      share: ({ title: proposal.title, url: proposal_url(proposal) } if @show_share_popup)
    }
  end

  # What the shared rating of a card needs to know about this proposal. A vote in favour
  # and against is not taken back, only changed, and it is not offered to share.
  def rating_attributes
    {
      agree_count: proposal.cached_votes_up,
      disagree_count: proposal.cached_votes_down,
      choice: rating_choice,
      agree_url: vote_url,
      disagree_url: vote_proposal_path(proposal, value: "no", offline_user_id: params[:offline_user_id]),
      fields: refresh_params,
      button: voting_allowed?
    }
  end

  private

    def rating_choice
      case voting_user&.voted_as_when_voted_for(proposal)
      when true then :agree
      when false then :disagree
      end
    end

    # A manager at the desk votes for the person standing in front of them.
    def voting_user
      return current_user if params[:offline_user_id].blank?

      current_user&.officing_manager? ? User.find(params[:offline_user_id]) : current_user
    end

    def voted?
      if @voted == true || @voted == false
        @voted
      else
        current_user&.voted_up_for?(proposal)
      end
    end

    def can_vote?
      proposal.votable_by?(current_user)
    end

    def permission_problem_key
      @permission_problem_key ||= @proposal_phase.permission_problem(current_user, location: :votes_component)
    end

    # Staff may always support. In the user view of the admin topbar the button
    # answers with the note a citizen gets (phase ended, sign in, restrictions).
    def user_view_permission_problem_key
      return if @proposal_phase.blank? || permission_problem_key.present?

      @user_view_permission_problem_key ||=
        helpers.user_view_permission_problem(@proposal_phase, location: :votes_component)
    end

    def user_view_cannot_vote_text
      cannot_vote_text(user_view_permission_problem_key)
    end

    def cannot_vote_text(problem_key = permission_problem_key)
      return nil if problem_key.blank?
      return nil if voted?
      return nil if @proposal_phase&.conditional_vote_possible_for?(current_user)

      text = t(
        path_to_key(problem_key),
        sign_in: link_to_signin(projekt_phase: @proposal_phase), sign_up: link_to_signup,
        guest_sign_in: link_to_guest_signin,
        enter_missing_user_data: link_to_enter_missing_user_data(projekt_phase: @proposal_phase),
        verify: link_to_verify_account,
        city: Setting["org_name"],
        geozones: @proposal_phase&.geozone_restrictions_formatted,
        registered_address_groupings: @proposal_phase&.registered_address_grouping_restriction_formatted,
        age_restriction: @proposal_phase&.age_restriction_formatted,
        restricted_streets: @proposal_phase&.street_restrictions_formatted,
        individual_group_values: @proposal_phase&.individual_group_value_restriction_formatted,
        max_supports: @proposal_phase&.max_supports_per_user
      )
      return text unless problem_key.in?(%i[not_logged_in guest_not_logged_in])

      safe_join([sanitize(text), link_to_sms_signin(projekt_phase: @proposal_phase)].compact, " ")
    end

    def path_to_key(problem_key)
      base = "custom.projekt_phases.permission_problem.votes_component"
      phase_key = "#{base}.#{@proposal_phase.name}.#{problem_key}" if @proposal_phase

      if phase_key && I18n.exists?(phase_key)
        phase_key
      else
        "#{base}.shared.#{problem_key}"
      end
    end
end

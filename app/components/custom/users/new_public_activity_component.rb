class Users::NewPublicActivityComponent < ApplicationComponent
  attr_reader :user
  delegate :current_user, :current_ability, :current_path_with_query_params, to: :helpers

  def initialize(user)
    @user = user
  end

  def valid_access?
    user.public_activity || authorized_current_user?
  end

  # Kept to the person, open only through staff rights: the user view shows what others see.
  def staff_only_access?
    !user.public_activity && current_user != user && authorized_current_user?
  end

  def current_filter
    if valid_filters.include?(params[:filter])
      params[:filter]
    else
      valid_filters.first
    end
  end

  def valid_filters
    @valid_filters ||= [
      ("proposals" if feature?(:proposals)),
      ("debates" if feature?(:debates)),
      ("budget_investments" if feature?(:budgets)),
      ("deficiency_reports" if feature?(:deficiency_reports)),
      "comments",
      ("follows" if valid_interests_access?(user))
    ].compact.select { |filter| send(filter).any? }
  end

  private

    def valid_interests_access?(user)
      user.public_interests || user == current_user
    end

    def resources
      list =
        case current_filter
        when "debates"
          debates
        when "proposals"
          proposals
        when "budget_investments"
          budget_investments
        when "deficiency_reports"
          deficiency_reports
        when "comments"
          comments
        end

      if current_filter == "follows"
        return follows.map(&:followable)
      end

      list.order(created_at: :desc).page(params[:page]).per(9)
    end

    def comments?
      current_filter == "comments"
    end

    def authorized_current_user?
      current_user == user || current_user&.moderator? || current_user&.administrator?
    end

    def proposals
      if authorized_current_user?
        @proposals ||= Proposal.where(author_id: user.id)
      else
        @proposals ||= Proposal.base_selection
                               .where(author_id: user.id)
                               .joins(:projekt_phase)
                               .merge(ProjektPhase.with_feature("form.anonimize_authors", "off"))
      end
    end

    def debates
      @debates ||= Debate.where(author_id: user.id)
    end

    def deficiency_reports
      @deficiency_reports ||= DeficiencyReport.accessible_by(current_ability).where(author_id: user.id)
    end

    def comments
      @comments ||= begin
        user_comments =
          Comment.not_valuations
                 .not_as_admin_or_moderator
                 .where(user_id: user.id)
                 .where.not(commentable_type: disabled_commentables)
                 .includes(:commentable)

        if own_profile?
          user_comments
        else
          user_comments.where.not(commentable_type: "Proposal", commentable_id: pending_proposal_ids)
        end
      end
    end

    def budget_investments
      @budget_investments ||= Budget::Investment.where(author_id: user.id)
    end

    def follows
      @follows ||= visible_follows.select { |follow| follow.followable.present? }
    end

    def visible_follows
      return user.follows if own_profile?

      user.follows.where.not(followable_type: "Proposal", followable_id: pending_proposal_ids)
    end

    def own_profile?
      current_user == user
    end

    # Proposals still waiting for an admin to accept them. Staff find them in
    # the admin area, so a profile leaves them out for staff too: the user view
    # of an admin then lists what a citizen sees.
    def pending_proposal_ids
      Proposal.where(admin_accepted: false).select(:id)
    end

    def count(filter)
      send(filter).count
    end

    def render_user_partial(filter)
      render "users/#{filter}", "#{filter}": send(filter).order(created_at: :desc).page(page)
    end

    def page
      params[:page]
    end

    def disabled_commentables
      [
        ("Debate" unless feature?(:debates)),
        ("Budget::Investment" unless feature?(:budgets)),
        (["Legislation::Question",
          "Legislation::Proposal",
          "Legislation::Annotation"] unless feature?(:legislation)),
        (["Poll", "Poll::Question"] unless feature?(:polls)),
        ("Proposal" unless feature?(:proposals))
      ].flatten.compact
    end

    # A profile says whose activity it is: the heading stands alone under the head of the page.
    def title
      current_user == user ? t("custom.users.my_activity") : t("custom.users.activity_of", name: user.name)
    end

    # The own account is spoken to, a profile is described.
    def empty_kind
      current_user == user ? :activity : :public_activity
    end

    def remote_url
      if controller_name == "account"
        refresh_activities_account_path
      elsif controller_name == "users"
        refresh_activities_user_path(user)
      end
    end
end

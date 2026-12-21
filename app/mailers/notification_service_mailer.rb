class NotificationServiceMailer < ApplicationMailer
  include CustomizableEmail
  helper TextWithLinksHelper
  helper :mailer

  def overdue_deficiency_reports(officer_id, overdue_reports_ids)
    @officer = DeficiencyReport::Officer.find(officer_id)
    @overdue_reports = DeficiencyReport.where(id: overdue_reports_ids)

    with_user(@officer.user) do
      mail_with_custom_template(nil, {
        "officer_name" => @officer.name,
        "recipient_greeting" => @officer.user.recipient_greeting,
        "overdue_count" => @overdue_reports.count
      }, to: @officer.email,
        default_subject: t("custom.notification_service_mailers.overdue_deficiency_reports.subject"))
    end
  end

  # The platform-wide escalation digest for officers who manage all Anliegen, so stuck cases stay
  # visible beyond the individually responsible officer.
  def overdue_deficiency_reports_overview(officer_id, overdue_reports_ids, fresh_reports_ids = [])
    @officer = DeficiencyReport::Officer.find(officer_id)
    return if @officer.user.blank?

    @fresh_reports_ids = Array(fresh_reports_ids)

    # Today's arrivals lead the list — partition rather than sort_by, so the order inside each group
    # is left alone (Ruby's sort_by is not stable).
    fresh, carried_over = DeficiencyReport.where(id: overdue_reports_ids)
                                          .includes(:responsible, :translations)
                                          .partition { |report| @fresh_reports_ids.include?(report.id) }
    @overdue_reports = fresh + carried_over

    with_user(@officer.user) do
      mail_with_custom_template(nil, {
        "officer_name" => @officer.name,
        "recipient_greeting" => @officer.user.recipient_greeting,
        "overdue_count" => @overdue_reports.count,
        "fresh_count" => @fresh_reports_ids.size
      }, to: @officer.email,
        default_subject: t("custom.notification_service_mailers.overdue_deficiency_reports_overview.subject"))
    end
  end

  # Options come through `with` params: on Ruby 3.2+ Rails 6.1 hands a mailer
  # action's keyword arguments over as a positional hash.
  def new_comments_for_deficiency_report(deficiency_report, last_notified_time)
    @officer = params[:officer]
    @deficiency_report = deficiency_report
    @new_comments = @deficiency_report.comments.where("created_at > ?", last_notified_time)
    @initial = params[:initial]
    email_to = @officer ? @officer.email : deficiency_report.responsible&.default_email
    return if email_to.blank?

    I18n.with_locale(@officer ? @officer.user.locale : :de) do
      @recipient_greeting =
        @officer ? @officer.user.recipient_greeting : t("mailer.recipient_greeting.without_name")
      mail_with_custom_template(nil, {
        "recipient_greeting" => @recipient_greeting,
        "deficiency_report_title" => @deficiency_report.title,
        "deficiency_report_url" => deficiency_report_url(@deficiency_report),
        "comment_count" => @new_comments.count
      }, to: email_to,
        default_subject: t(
          "custom.notification_service_mailers.new_comments_for_deficiency_report.subject",
          deficiency_report_title: @deficiency_report.title.truncate(30)
        ))
    end
  end

  def not_assigned_deficiency_reports(user_id, not_assigned_reports_ids)
    @user = User.find(user_id)
    @not_assigned_reports = DeficiencyReport.where(id: not_assigned_reports_ids)

    with_user(@user) do
      mail_with_custom_template(nil, {
        "admin_name" => @user.name,
        "recipient_greeting" => @user.recipient_greeting,
        "not_assigned_count" => @not_assigned_reports.count
      }, to: @user.email,
        default_subject: t("custom.notification_service_mailers.not_assigned_deficiency_reports.subject"))
    end
  end

  def new_proposal(user_id, proposal_id)
    @user = User.find(user_id)
    @proposal = Proposal.find(proposal_id)
    @projekt_phase = @proposal&.projekt_phase

    with_user(@user) do
      mail_with_custom_template(@projekt_phase, {
        "username" => @user.username,
        "recipient_greeting" => @user.recipient_greeting,
        "proposal_title" => @proposal.title,
        "proposal_url" => proposal_url(@proposal)
      }, to: @user.email, default_subject: t("custom.notification_service_mailers.new_proposal.subject"))
    end
  end

  # Names projekt, phase and time of the entry and links to the entries in /adm; never the answers.
  def new_formular_answer(user_id, formular_answer_id)
    @user = User.find(user_id)
    formular_answer = FormularAnswer.find(formular_answer_id)
    @projekt_phase = formular_answer.formular.projekt_phase

    with_user(@user) do
      @projekt_title = @projekt_phase.projekt.page.title
      @phase_title = @projekt_phase.title
      @answer_time = I18n.l(formular_answer.created_at, format: :long)
      @answers_url = formular_answers_adm_projekts_phase_url(@projekt_phase)

      mail_with_custom_template(@projekt_phase, {
        "username" => @user.username,
        "recipient_greeting" => @user.recipient_greeting,
        "projekt_title" => @projekt_title,
        "phase_title" => @phase_title,
        "answer_time" => @answer_time,
        "answers_url" => @answers_url
      }, to: @user.email,
         default_subject: t("custom.notification_service_mailers.new_formular_answer.subject"))
    end
  end

  def new_debate(user_id, debate_id)
    @user = User.find(user_id)
    @debate = Debate.find(debate_id)
    @projekt_phase = @debate&.projekt_phase

    subject = t("custom.notification_service_mailers.new_debate.subject")

    with_user(@user) do
      mail(to: @user.email, subject: subject)
    end
  end

  def new_poll(user_id, poll_id)
    @user = User.find(user_id)
    @poll = Poll.find(poll_id)
    @projekt_phase = @poll&.projekt_phase

    offer_unfollow_without_sign_in(@user)

    with_user(@user) do
      mail_with_custom_template(@projekt_phase, {
        "username" => @user.username,
        "recipient_greeting" => @user.recipient_greeting,
        "poll_title" => @poll.title,
        "poll_url" => poll_url(@poll)
      }, to: @user.email, default_subject: t("custom.notification_service_mailers.new_poll.subject"))
    end
  end

  def new_comment(user_id, comment_id)
    @user = User.find(user_id)
    @comment = Comment.find(comment_id)
    @projekt_phase = @comment&.commentable if @comment&.commentable.is_a?(ProjektPhase)

    with_user(@user) do
      mail_with_custom_template(@projekt_phase, {
        "username" => @user.username,
        "recipient_greeting" => @user.recipient_greeting,
        "comment_body" => @comment.body.truncate(100),
        "comment_url" => comment_url(@comment)
      }, to: @user.email, default_subject: t("custom.notification_service_mailers.new_comment.subject"))
    end
  end

  def new_contribution_comment(user_id, comment_id)
    @user = User.find(user_id)
    @comment = Comment.find(comment_id)

    with_user(@user) do
      mail_with_custom_template(nil, {
        "username" => @user.username,
        "recipient_greeting" => @user.recipient_greeting,
        "comment_body" => @comment.body.truncate(100),
        "comment_url" => comment_url(@comment)
      }, to: @user.email,
        default_subject: t("custom.notification_service_mailers.new_contribution_comment.subject"))
    end
  end

  def new_deficiency_report(user_id, deficiency_report_id)
    @user = User.find(user_id)
    @deficiency_report = DeficiencyReport.find(deficiency_report_id)

    with_user(@user) do
      mail_with_custom_template(nil, {
        "username" => @user.username,
        "recipient_greeting" => @user.recipient_greeting,
        "deficiency_report_id" => @deficiency_report.id,
        "deficiency_report_title" => @deficiency_report.title,
        "deficiency_report_url" => deficiency_report_url(@deficiency_report)
      }, to: @user.email,
        default_subject: t("custom.notification_service_mailers.new_deficiency_report.subject",
                           identifier: "#{@deficiency_report.id}: #{@deficiency_report.title.first(50)}"))
    end
  end

  def new_manual_verification_request(user_to_notify_id, user_to_verify_id)
    @user_to_notify = User.find(user_to_notify_id)
    @user_to_verify = User.find(user_to_verify_id)

    subject = t("custom.notification_service_mailers.new_manual_verification_request.subject")

    with_user(@user_to_notify) do
      mail(to: @user_to_notify.email, subject: subject)
    end
  end

  def projekt_questions(user_id, projekt_phase_id)
    @user = User.find(user_id)
    @projekt_phase = ProjektPhase.find(projekt_phase_id)
    @url = page_url(@projekt_phase.projekt.page.slug, projekt_phase_id: @projekt_phase.id, anchor: "filter-subnav")

    offer_unfollow_without_sign_in(@user)

    with_user(@user) do
      mail_with_custom_template(@projekt_phase, {
        "username" => @user.username,
        "recipient_greeting" => @user.recipient_greeting,
        "phase_url" => @url
      }, to: @user.email, default_subject: t("custom.notification_service_mailers.projekt_questions.subject"))
    end
  end

  def projekt_arguments(user_id, projekt_phase_id)
    @user = User.find(user_id)
    @projekt_phase = ProjektPhase.find(projekt_phase_id)
    @url = page_url(@projekt_phase.projekt.page.slug, projekt_phase_id: @projekt_phase.id, anchor: "filter-subnav")

    offer_unfollow_without_sign_in(@user)

    with_user(@user) do
      mail_with_custom_template(@projekt_phase, {
        "username" => @user.username,
        "recipient_greeting" => @user.recipient_greeting,
        "phase_url" => @url
      }, to: @user.email, default_subject: t("custom.notification_service_mailers.projekt_arguments.subject"))
    end
  end

  def new_budget_investment(user_id, investment_id)
    @user = User.find(user_id)
    @investment = Budget::Investment.find(investment_id)
    @projekt = @investment&.projekt
    @projekt_phase = @investment.budget&.projekt_phase

    with_user(@user) do
      mail_with_custom_template(@projekt_phase, {
        "username" => @user.username,
        "recipient_greeting" => @user.recipient_greeting,
        "investment_title" => @investment.title,
        "investment_url" => budget_investment_url(@investment.budget, @investment),
        "projekt_title" => @projekt&.name,
        "projekt_url" => @projekt&.page ? page_url(@projekt.page.slug) : ""
      }, to: @user.email, default_subject: t("custom.notification_service_mailers.new_budget_investment.subject"))
    end
  end

  def new_projekt_notification(user_id, projekt_notification_id)
    @user = User.find(user_id)
    @projekt_notification = ProjektNotification.find(projekt_notification_id)
    @projekt_phase = @projekt_notification.projekt_phase
    @url = page_url(@projekt_phase.projekt.page.slug, projekt_phase_id: @projekt_phase.id, anchor: "filter-subnav")

    offer_unfollow_without_sign_in(@user)

    with_user(@user) do
      mail_with_custom_template(@projekt_phase, {
        "username" => @user.username,
        "recipient_greeting" => @user.recipient_greeting,
        "phase_url" => @url
      }, to: @user.email, default_subject: t("custom.notification_service_mailers.new_projekt_notification.subject"))
    end
  end

  def new_projekt_event(user_id, projekt_event_id)
    @user = User.find(user_id)
    @projekt_event = ProjektEvent.find(projekt_event_id)
    @projekt_phase = @projekt_event.projekt_phase
    # The mail links to the event's own page. phase_url stays a variable so that
    # templates customised before the event page existed keep their link.
    @url = projekt_event_url(@projekt_event)
    phase_url = page_url(@projekt_phase.projekt.page.slug, projekt_phase_id: @projekt_phase.id, anchor: "filter-subnav")

    offer_unfollow_without_sign_in(@user)

    with_user(@user) do
      mail_with_custom_template(@projekt_phase, {
        "username" => @user.username,
        "recipient_greeting" => @user.recipient_greeting,
        "event_url" => @url,
        "phase_url" => phase_url
      }, to: @user.email, default_subject: t("custom.notification_service_mailers.new_projekt_event.subject"))
    end
  end

  def new_projekt_milestone(user_id, projekt_milestone_id)
    @user = User.find(user_id)
    @projekt_milestone = Milestone.find(projekt_milestone_id)

    if @projekt_milestone.milestoneable.is_a?(ProjektPhase)
      @projekt_phase = @projekt_milestone.milestoneable
      @url = page_url(@projekt_phase.projekt.page.slug, projekt_phase_id: @projekt_phase.id, anchor: "filter-subnav")
    else
      return
    end

    offer_unfollow_without_sign_in(@user)

    with_user(@user) do
      mail_with_custom_template(@projekt_phase, {
        "username" => @user.username,
        "recipient_greeting" => @user.recipient_greeting,
        "phase_url" => @url
      }, to: @user.email, default_subject: t("custom.notification_service_mailers.new_projekt_milestone.subject"))
    end
  end

  def new_projekt_livestream(user_id, projekt_livestream_id)
    @user = User.find(user_id)
    @projekt_livestream = ProjektLivestream.find(projekt_livestream_id)
    @projekt_phase = @projekt_livestream.projekt_phase
    @url = page_url(@projekt_phase.projekt.page.slug, projekt_phase_id: @projekt_phase.id, anchor: "filter-subnav")

    offer_unfollow_without_sign_in(@user)

    with_user(@user) do
      mail_with_custom_template(@projekt_phase, {
        "username" => @user.username,
        "recipient_greeting" => @user.recipient_greeting,
        "phase_url" => @url
      }, to: @user.email, default_subject: t("custom.notification_service_mailers.new_projekt_livestream.subject"))
    end
  end

  def user_reverification_failed(user_id)
    @user = User.find(user_id)
    return if @user.email.blank?

    @base_url = Setting["url"]

    with_user(@user) do
      mail_with_custom_template(nil, {
        "last_name" => @user.last_name,
        "recipient_greeting" => @user.recipient_greeting,
        "base_url" => @base_url
      }, to: @user.email, default_subject: t("custom.notification_service_mailers.user_reverification_failed.subject"))
    end
  end

  def user_reverification_succeeded(user_id)
    @user = User.find(user_id)

    with_user(@user) do
      mail_with_custom_template(nil, {
        "last_name" => @user.last_name,
        "recipient_greeting" => @user.recipient_greeting
      }, to: @user.email, default_subject: t("custom.notification_service_mailers.user_reverification_succeeded.subject"))
    end
  end

  def new_topic(user_id, community_id, topic_id)
    @user = User.find(user_id)
    @community = Community.find(community_id)
    @topic = Topic.find(topic_id)

    subject = t("custom.notification_service_mailers.new_topic.subject")

    with_user(@user) do
      mail(to: @user.email, subject: subject)
    end
  end

  def new_proposal_notification(user_id, proposal_notification_id)
    @user = User.find(user_id)
    @proposal_notification = ProposalNotification.find(proposal_notification_id)
    @proposal = @proposal_notification.proposal

    subject = t("custom.notification_service_mailers.new_proposal_notification.subject", proposal_title: @proposal.title)

    with_user(@user) do
      mail(to: @user.email, subject: subject)
    end
  end

  def memo(memo_id, user_id)
    @user = User.find(user_id)
    @memo = Memo.find(memo_id)
    @root_memoable = @memo.root_memoable

    @root_memoable_url = case @root_memoable
                         when Budget::Investment
                           adm_projekts_phase_budget_investment_url(@root_memoable.projekt_phase, @root_memoable)
                         when Proposal
                           adm_projekts_phase_proposal_url(@root_memoable.projekt_phase, @root_memoable)
                         when Idea
                           adm_ideas_idea_url(@root_memoable)
                         when MunicipalPlan
                           adm_municipal_plans_municipal_plan_url(@root_memoable)
                         when DeficiencyReport
                           adm_deficiency_reports_deficiency_report_url(@root_memoable)
                         end

    subject = t("custom.notification_service_mailers.memo.subject")

    with_user(@user) do
      mail(to: @user.email, subject: subject)
    end
  end

  def new_projekt(user_id, projekt_id)
    @user = User.find(user_id)
    @projekt = Projekt.find(projekt_id)

    subject = t("custom.notification_service_mailers.new_projekt.subject", projekt_title: @projekt.title)

    with_user(@user) do
      mail(to: @user.email, subject: subject)
    end
  end

  private

    # Mails to the followers of a projekt carry the key of the account, so
    # "Abbestellen" opens the subscriptions page, where each followed projekt has
    # its own switch and no sign-in is needed.
    def offer_unfollow_without_sign_in(user)
      user.add_subscriptions_token
      @subscriptions_token = user.subscriptions_token
    end

    def with_user(user)
      I18n.with_locale(user.locale) do
        yield
      end
    end
end

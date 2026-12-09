class ProposalNotificationsController < ApplicationController
  load_and_authorize_resource except: [:new]

  def new
    @proposal = Proposal.find(params[:proposal_id])
    @notification = ProposalNotification.new(proposal_id: @proposal.id)
    authorize! :new, @notification
  end

  def create
    @notification = ProposalNotification.new(proposal_notification_params)
    @proposal = Proposal.find(proposal_notification_params[:proposal_id])
    if @notification.save
      NotificationServices::NewProposalNotificationNotifier.new(@notification.id).call
      redirect_to messages_proposal_dashboard_path(@proposal_notification.proposal), notice: I18n.t("flash.actions.create.proposal_notification")
    else
      render :new
    end
  end

  def show
    @notification = ProposalNotification.find(params[:id])
  end

  def edit
    @proposal = @proposal_notification.proposal
  end

  def update
    if @proposal_notification.update(proposal_notification_params)
      redirect_to messages_proposal_dashboard_path(@proposal_notification.proposal),
                  notice: t("custom.proposals.dashboard.notifications.updated")
    else
      @proposal = @proposal_notification.proposal
      render :edit
    end
  end

  def destroy
    fallback_path = messages_proposal_dashboard_path(@proposal_notification.proposal)

    if @proposal_notification.destroy
      redirect_back fallback_location: fallback_path, notice: t("custom.proposals.dashboard.notifications.deleted")
    else
      redirect_back fallback_location: fallback_path,
                    alert: t("custom.proposals.dashboard.notifications.not_deleted")
    end
  end

  private

    def proposal_notification_params
      params.require(:proposal_notification).permit(allowed_params)
    end

    def allowed_params
      [:title, :body, :proposal_id]
    end
end

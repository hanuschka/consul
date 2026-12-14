load Rails.root.join("app", "controllers", "dashboard", "mailing_controller.rb")

class Dashboard::MailingController < Dashboard::BaseController
  # In the new design the page "Material" of the dashboard sends the template: the author
  # stays there and reads that it is on its way.
  def create
    authorize! :manage_mailing, proposal

    Dashboard::Mailer.forward(proposal).deliver_later
    redirect_to after_create_path, flash: { notice: t("dashboard.mailing.create.sent") }
  end

  private

    def after_create_path
      if Setting.new_design_enabled?
        proposal_dashbord_campaign_path(proposal)
      else
        new_proposal_dashboard_mailing_path(proposal)
      end
    end
end

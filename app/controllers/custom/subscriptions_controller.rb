load Rails.root.join("app", "controllers", "subscriptions_controller.rb")

class SubscriptionsController < ApplicationController
  # The switches of the page save at once (Admin::LivesubmitCheckbox), also with the key from
  # the e-mail: their request gets an empty answer and the page stays where it is. A form sent
  # the old way still comes back to the page with a message.
  def update
    @user.update!(subscriptions_params)

    respond_to do |format|
      format.html do
        redirect_to edit_subscriptions_path(token: @user.subscriptions_token),
                    notice: t("flash.actions.save_changes.notice")
      end
      format.js { head :no_content }
    end
  end
end

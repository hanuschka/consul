load Rails.root.join("app", "controllers", "topics_controller.rb")

class TopicsController < ApplicationController
  before_action :ensure_communitable_visible

  private

    def ensure_communitable_visible
      if @community.communitable_hidden_from?(current_user)
        redirect_to proposals_path, notice: t("proposals.notice.not_public_yet")
      end
    end
end

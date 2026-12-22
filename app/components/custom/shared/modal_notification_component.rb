class Shared::ModalNotificationComponent < ApplicationComponent
  TITLE_ID = "currentModalNotification-title".freeze

  delegate :cookies, to: :helpers

  def initialize
  end

  def render?
    klaro_cookie_present? && modal_notification.present?
  end

  private

    def modal_notification
      @modal_notification ||= ModalNotification.current
    end

    def title
      modal_notification.title
    end

    def klaro_cookie_present?
      cookies[:klaro]
    end
end

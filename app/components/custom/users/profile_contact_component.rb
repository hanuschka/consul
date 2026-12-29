# frozen_string_literal: true

# How to reach the person of a public profile, in the head of the profile
# (Users::ProfileBannerComponent#with_contact; decided 05.12.2026, galerie/nutzerkonto): the
# button that writes a private message, or a quiet line that says why there is none. An
# administrator also reads the e-mail address.
class Users::ProfileContactComponent < ApplicationComponent
  def initialize(user:)
    @user = user
  end

  def render?
    @user != current_user
  end

  # :closed the person takes no private messages, :own_reception_required the reader has to
  # take them first, :open the way to the message.
  def state
    if !@user.email_on_direct_message?
      :closed
    elsif current_user && !current_user.may_send_direct_messages?
      :own_reception_required
    else
      :open
    end
  end

  def email?
    current_user&.administrator?
  end

  # The switch that lets the reader take private messages, in the settings of the account.
  def settings_link
    link_to t("custom.users.settings"),
            account_path(view: "settings", anchor: "switch_email_on_direct_message")
  end
end

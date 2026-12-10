# The page "Benachrichtigungen". This file stands for the whole component and does not load
# the original: a component finds its template beside the file that first names the class,
# so only like this the template of this folder is the one shown.
class Subscriptions::EditComponent < ApplicationComponent
  attr_reader :user

  def initialize(user)
    @user = user
  end

  private

    # Everything the page has always offered, in the order of "Mein Konto" and with its
    # short names; the reminder of unread notifications is only here.
    def email_attributes
      %i[email_on_comment email_on_comment_reply email_on_direct_message newsletter email_digest]
    end

    def subscriptions_path_with_token
      subscriptions_path(token: user.subscriptions_token)
    end

    def projekt_subscriptions
      @projekt_subscriptions ||= ProjektSubscription.active_for_user(user).to_a
    end

    def projekt_toggle_path
      ->(projekt) {
        update_projekt_subscriptions_path(projekt_id: projekt.id, token: user.subscriptions_token)
      }
    end
end

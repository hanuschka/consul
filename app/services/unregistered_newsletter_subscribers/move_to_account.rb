class UnregisteredNewsletterSubscribers::MoveToAccount < ApplicationService
  def initialize(user)
    @user = user
  end

  def call
    unregistered_newsletter_subscriber = UnregisteredNewsletterSubscriber.find_by(email: @user.email)
    return if unregistered_newsletter_subscriber.nil?

    UnregisteredNewsletterSubscriber.transaction do
      if unregistered_newsletter_subscriber.confirmed?
        @user.update_columns(newsletter: true)
      end

      unregistered_newsletter_subscriber.destroy!
    end
  end
end

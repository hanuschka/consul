class UnregisteredNewsletterSubscribersController < ApplicationController
  skip_authorization_check
  skip_forgery_protection only: :unsubscribe_one_click
  rate_limit to: 5, within: 1.hour, only: :create, with: -> { answer_without_subscribing }
  invisible_captcha only: [:create], honeypot: :subtitle, scope: :unregistered_newsletter_subscriber,
                    on_spam: :answer_without_subscribing, on_timestamp_spam: :answer_without_subscribing

  def create
    @email_input = unregistered_newsletter_reciever_params[:email].presence

    if @email_input
      UnregisteredNewsletterSubscriber.expired.where(email: @email_input).delete_all
      @existing_user = User.find_by(email: @email_input.strip.downcase)
      @existing_unregistered_newsletter_subscriber = UnregisteredNewsletterSubscriber.find_by(
        email: @email_input
      )
    end

    if @existing_user.present?
      Mailer.newsletter_subscription_for_existing_user(@existing_user).deliver_later
      @subscriber_email = @existing_user.email

    elsif @existing_unregistered_newsletter_subscriber.present?
      @subscriber_email = @existing_unregistered_newsletter_subscriber.email

      if @existing_unregistered_newsletter_subscriber.not_confirmed?
        NewsletterSubscriptionMailer
          .with(unregistered_newsletter_subscriber: @existing_unregistered_newsletter_subscriber)
          .confirm(@existing_unregistered_newsletter_subscriber.email)
          .deliver_later
      end

    else
      @unregistered_newsletter_subscriber =
        UnregisteredNewsletterSubscriber.new(
          email: @email_input
        )

      if @unregistered_newsletter_subscriber.save
        NewsletterSubscriptionMailer
          .with(unregistered_newsletter_subscriber: @unregistered_newsletter_subscriber)
          .confirm(@unregistered_newsletter_subscriber.email)
          .deliver_later

        @subscriber_email = @unregistered_newsletter_subscriber.email
      else
        respond_to do |format|
          format.js { render "errors" }
        end
      end

    end
  end

  def confirm_subscription
    subscriber = UnregisteredNewsletterSubscriber.not_expired.find_by(confirmation_token: params[:confirmation_token])

    if subscriber
      subscriber.update!(confirmed: true)
      redirect_to root_path, notice: t("custom.newsletters.subscription.successfully_subscribed")
    else
      redirect_to root_path, alert: t("custom.newsletters.subscription.invalid_token")
    end
  end

  def unsubscribe
    subscriber = subscriber_for_unsubscribe_token

    if subscriber
      subscriber.destroy!
      redirect_to root_path, notice: t("custom.newsletters.subscription.successfully_unsubscribed")
    else
      redirect_to root_path, alert: t("custom.newsletters.subscription.invalid_token")
    end
  end

  def unsubscribe_one_click
    subscriber_for_unsubscribe_token&.destroy!

    head :ok
  end

  private

    def subscriber_for_unsubscribe_token
      UnregisteredNewsletterSubscriber.find_by(unsubscribe_token: params[:unsubscribe_token])
    end

    def answer_without_subscribing
      @subscriber_email = params.dig(:unregistered_newsletter_subscriber, :email).to_s
      render :create
    end

    def unregistered_newsletter_reciever_params
      params.require(:unregistered_newsletter_subscriber).permit(
        :email
      )
    end
end

require "rails_helper"

describe "Signing up for the newsletter without an account", type: :request do
  def sign_up(email)
    post unregistered_newsletter_subscribers_path,
         params: { unregistered_newsletter_subscriber: { email: email } }, xhr: true
  end

  describe "sign-up form" do
    it "stores a new address as unconfirmed and sends the confirmation email" do
      expect { sign_up("guest@example.org") }.to have_enqueued_mail(NewsletterSubscriptionMailer, :confirm)

      expect(UnregisteredNewsletterSubscriber.find_by!(email: "guest@example.org")).not_to be_confirmed
      expect(response.media_type).to eq "text/javascript"
      expect(response.body).to include "guest@example.org"
    end

    it "stores nothing for the address of an account and points its owner to the account by email" do
      create(:user, email: "lena@example.org")

      expect { sign_up("lena@example.org") }
        .to have_enqueued_mail(Mailer, :newsletter_subscription_for_existing_user)

      expect(UnregisteredNewsletterSubscriber.count).to eq 0
    end

    it "sends the confirmation email again for an address that is not confirmed yet" do
      UnregisteredNewsletterSubscriber.create!(email: "guest@example.org")

      expect { sign_up("guest@example.org") }.to have_enqueued_mail(NewsletterSubscriptionMailer, :confirm)

      expect(UnregisteredNewsletterSubscriber.count).to eq 1
    end

    it "sends nothing for an address that is already confirmed" do
      UnregisteredNewsletterSubscriber.create!(email: "guest@example.org", confirmed: true)

      expect { sign_up("guest@example.org") }.not_to have_enqueued_mail

      expect(UnregisteredNewsletterSubscriber.count).to eq 1
    end

    it "stores an address a second time when it is spelled with other capitals" do
      UnregisteredNewsletterSubscriber.create!(email: "guest@example.org", confirmed: true)

      sign_up("Guest@Example.org")

      expect(UnregisteredNewsletterSubscriber.pluck(:email))
        .to contain_exactly("guest@example.org", "Guest@Example.org")
    end

    it "stores the address of an account when it is spelled with other capitals" do
      create(:user, email: "lena@example.org")

      sign_up("Lena@Example.org")

      expect(UnregisteredNewsletterSubscriber.pluck(:email)).to eq ["Lena@Example.org"]
    end

    it "answers an invalid e-mail address with the error script" do
      sign_up("keine-adresse")

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "text/javascript"
      expect(UnregisteredNewsletterSubscriber.count).to eq 0
    end
  end

  describe "confirmation link" do
    let(:subscriber) { UnregisteredNewsletterSubscriber.create!(email: "guest@example.org") }

    it "confirms the subscription" do
      get unregistered_newsletter_subscribers_confirm_subscription_path(subscriber.confirmation_token)

      expect(subscriber.reload).to be_confirmed
      expect(response).to redirect_to(root_path)
      expect(flash[:notice]).to be_present
    end

    it "still works a year later" do
      subscriber

      travel_to(1.year.from_now) do
        get unregistered_newsletter_subscribers_confirm_subscription_path(subscriber.confirmation_token)
      end

      expect(subscriber.reload).to be_confirmed
    end

    it "confirms nobody with a wrong token" do
      subscriber

      get unregistered_newsletter_subscribers_confirm_subscription_path("wrong")

      expect(subscriber.reload).not_to be_confirmed
      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to be_present
    end
  end

  describe "unsubscribe link" do
    let(:subscriber) { UnregisteredNewsletterSubscriber.create!(email: "guest@example.org", confirmed: true) }

    it "erases the subscriber" do
      get unregistered_newsletter_subscribers_unsubscribe_path(subscriber.unsubscribe_token)

      expect(UnregisteredNewsletterSubscriber.count).to eq 0
      expect(response).to redirect_to(root_path)
      expect(flash[:notice]).to be_present
    end

    it "erases nobody with a wrong token" do
      subscriber

      get unregistered_newsletter_subscribers_unsubscribe_path("wrong")

      expect(UnregisteredNewsletterSubscriber.count).to eq 1
      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to be_present
    end
  end
end

require "rails_helper"

describe "Signing up for the newsletter without an account", type: :request do
  def open_start_page
    set_setting("welcomepage.newsletter_subscription", true)
    get root_path
    travel 3.seconds
  end

  def post_sign_up(email, honeypot: nil)
    post unregistered_newsletter_subscribers_path,
         params: { unregistered_newsletter_subscriber: { email: email, subtitle: honeypot }.compact }, xhr: true
  end

  def sign_up(email)
    open_start_page
    post_sign_up(email)
  end

  describe "bot check" do
    it "stores nothing and sends nothing when the form was never opened" do
      expect { post_sign_up("guest@example.org") }.not_to have_enqueued_mail

      expect(UnregisteredNewsletterSubscriber.count).to eq 0
      expect(response.body).to include "guest@example.org"
    end

    it "answers with valid JavaScript whatever was typed" do
      post_sign_up("bot\\\n\"mail")

      expect(response.body).not_to include "bot\\\n"
      expect(response.body).to include "bot\\\\\\n"
    end

    it "stores nothing and sends nothing when the hidden field is filled in" do
      open_start_page

      expect { post_sign_up("guest@example.org", honeypot: "Buy now") }.not_to have_enqueued_mail

      expect(UnregisteredNewsletterSubscriber.count).to eq 0
      expect(response.body).to include "guest@example.org"
    end

    it "stores nothing and sends nothing when the form is sent right after opening the page" do
      set_setting("welcomepage.newsletter_subscription", true)
      get root_path

      expect { post_sign_up("guest@example.org") }.not_to have_enqueued_mail

      expect(UnregisteredNewsletterSubscriber.count).to eq 0
    end

    it "shows the hidden field in the form on the start page" do
      open_start_page

      expect(response.body).to include "unregistered_newsletter_subscriber[subtitle]"
    end
  end

  describe "limit per visitor" do
    let(:cache) { ActiveSupport::Cache::MemoryStore.new }

    before do
      allow(Rails.cache).to receive(:increment) { |*args, **options| cache.increment(*args, **options) }
    end

    it "takes five sign-ups within an hour and turns away the sixth without storing or sending anything" do
      5.times { |n| sign_up("guest#{n}@example.org") }

      expect(UnregisteredNewsletterSubscriber.count).to eq 5

      expect { sign_up("guest5@example.org") }.not_to have_enqueued_mail

      expect(UnregisteredNewsletterSubscriber.count).to eq 5
      expect(response.body).to include "guest5@example.org"
    end

    it "takes sign-ups again an hour later" do
      6.times { |n| sign_up("guest#{n}@example.org") }

      travel 61.minutes

      expect { sign_up("late@example.org") }.to have_enqueued_mail(NewsletterSubscriptionMailer, :confirm)
      expect(UnregisteredNewsletterSubscriber.find_by(email: "late@example.org")).to be_present
    end
  end

  describe "sign-up form" do
    it "stores a new address as unconfirmed and sends the confirmation email" do
      expect { sign_up("guest@example.org") }.to have_enqueued_mail(NewsletterSubscriptionMailer, :confirm)

      expect(UnregisteredNewsletterSubscriber.find_by!(email: "guest@example.org")).not_to be_confirmed
      expect(response.media_type).to eq "text/javascript"
      expect(response.body).to include "guest@example.org"
    end

    it "answers with a notice in place of the form that takes the focus" do
      sign_up("guest@example.org")

      expect(response.body).to include("dt-notice -success js-newsletter-answer")
      expect(response.body).to include('role=\\"status\\"')
      expect(response.body).to include('.trigger("focus")')
    end

    it "answers an address that is already confirmed in the tone of a hint" do
      UnregisteredNewsletterSubscriber.create!(email: "guest@example.org", confirmed: true)

      sign_up("guest@example.org")

      expect(response.body).to include("dt-notice -info js-newsletter-answer")
      expect(response.body).to include(I18n.t("custom.newsletters.subscription.already_subscribed",
                                              email: "guest@example.org"))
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

    it "starts afresh for an address whose sign-up expired unconfirmed" do
      old_sign_up = UnregisteredNewsletterSubscriber.create!(email: "guest@example.org", created_at: 15.days.ago)

      expect { sign_up("guest@example.org") }.to have_enqueued_mail(NewsletterSubscriptionMailer, :confirm)

      new_sign_up = UnregisteredNewsletterSubscriber.sole
      expect(new_sign_up.id).not_to eq old_sign_up.id
      expect(new_sign_up.confirmation_token).not_to eq old_sign_up.confirmation_token
    end

    it "sends nothing for an address that is already confirmed" do
      UnregisteredNewsletterSubscriber.create!(email: "guest@example.org", confirmed: true)

      expect { sign_up("guest@example.org") }.not_to have_enqueued_mail

      expect(UnregisteredNewsletterSubscriber.count).to eq 1
    end

    it "stores an address only once whatever capitals are used" do
      UnregisteredNewsletterSubscriber.create!(email: "guest@example.org", confirmed: true)

      expect { sign_up(" Guest@Example.org ") }.not_to have_enqueued_mail

      expect(UnregisteredNewsletterSubscriber.pluck(:email)).to eq ["guest@example.org"]
    end

    it "stores a new address in lower case" do
      sign_up("Guest@Example.org")

      expect(UnregisteredNewsletterSubscriber.pluck(:email)).to eq ["guest@example.org"]
    end

    it "recognises the address of an account whatever capitals are used" do
      create(:user, email: "lena@example.org")

      expect { sign_up("Lena@Example.org") }
        .to have_enqueued_mail(Mailer, :newsletter_subscription_for_existing_user)

      expect(UnregisteredNewsletterSubscriber.count).to eq 0
    end

    it "answers an invalid e-mail address with the error script" do
      sign_up("keine-adresse")

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "text/javascript"
      expect(UnregisteredNewsletterSubscriber.count).to eq 0
    end
  end

  describe "malformed addresses" do
    %w[a..b@gmail.com .ab@gmail.com ab.@gmail.com].each do |email|
      it "refuses #{email} without storing or sending anything" do
        expect { sign_up(email) }.not_to have_enqueued_mail

        expect(UnregisteredNewsletterSubscriber.count).to eq 0
        expect(response.body).not_to include I18n.t("custom.newsletters.subscription.please_confirm", email: email)
      end
    end

    it "accepts a single dot before the @" do
      expect { sign_up("a.b@gmail.com") }.to have_enqueued_mail(NewsletterSubscriptionMailer, :confirm)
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

    it "still works 13 days later" do
      subscriber

      travel_to(13.days.from_now) do
        get unregistered_newsletter_subscribers_confirm_subscription_path(subscriber.confirmation_token)
      end

      expect(subscriber.reload).to be_confirmed
    end

    it "shows the message for an invalid link 15 days later" do
      subscriber

      travel_to(15.days.from_now) do
        get unregistered_newsletter_subscribers_confirm_subscription_path(subscriber.confirmation_token)
      end

      expect(subscriber.reload).not_to be_confirmed
      expect(flash[:alert]).to eq I18n.t("custom.newsletters.subscription.invalid_token")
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

  describe "one-click unsubscribe of a mail program" do
    let(:subscriber) { UnregisteredNewsletterSubscriber.create!(email: "guest@example.org", confirmed: true) }

    around do |example|
      ActionController::Base.allow_forgery_protection = true
      example.run
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    it "erases the subscriber without an authenticity token" do
      post unregistered_newsletter_subscribers_unsubscribe_path(subscriber.unsubscribe_token),
           params: { "List-Unsubscribe" => "One-Click" }

      expect(UnregisteredNewsletterSubscriber.count).to eq 0
      expect(response).to have_http_status(:ok)
    end

    it "erases nobody with a wrong token and still answers" do
      subscriber

      post unregistered_newsletter_subscribers_unsubscribe_path("wrong")

      expect(UnregisteredNewsletterSubscriber.count).to eq 1
      expect(response).to have_http_status(:ok)
    end
  end
end

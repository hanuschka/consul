require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

describe "Newsletter sign-up with the address of an account", type: :request do
  include ActiveJob::TestHelper

  def sign_up(email, honeypot: nil)
    set_setting("welcomepage.newsletter_subscription", true)
    get root_path
    travel 3.seconds
    attributes = { email: email, subtitle: honeypot }.compact
    post unregistered_newsletter_subscribers_path,
         params: { unregistered_newsletter_subscriber: attributes }, xhr: true
  end

  it "points the owner to the account instead of sending a confirmation link" do
    owner = create(:user, email: "lena@example.org")

    expect { sign_up("lena@example.org") }
      .to have_enqueued_mail(Mailer, :newsletter_subscription_for_existing_user).with(owner)
      .and not_have_enqueued_mail(NewsletterSubscriptionMailer, :confirm)

    expect(UnregisteredNewsletterSubscriber.count).to eq 0
    expect(response.body).to include "lena@example.org"
  end

  # pins today's behaviour: the account does not have to be confirmed
  it "also writes to the owner of an account that is not confirmed yet" do
    owner = create(:user, :unconfirmed, email: "lena@example.org")

    expect { sign_up("lena@example.org") }
      .to have_enqueued_mail(Mailer, :newsletter_subscription_for_existing_user).with(owner)
  end

  # pins today's behaviour: the newsletter switch of the account is not looked at
  it "also writes to an account that already receives the newsletter" do
    owner = create(:user, email: "lena@example.org").tap { |user| user.update_column(:newsletter, true) }

    expect { sign_up("lena@example.org") }
      .to have_enqueued_mail(Mailer, :newsletter_subscription_for_existing_user).with(owner)
  end

  it "writes to the account and not to a pending sign-up with the same address" do
    owner = create(:user, email: "lena@example.org")
    UnregisteredNewsletterSubscriber.create!(email: "lena@example.org")

    expect { sign_up("lena@example.org") }
      .to have_enqueued_mail(Mailer, :newsletter_subscription_for_existing_user).with(owner)
      .and not_have_enqueued_mail(NewsletterSubscriptionMailer, :confirm)
  end

  it "sends nothing to the account when the hidden field is filled in" do
    create(:user, email: "lena@example.org")

    expect { sign_up("lena@example.org", honeypot: "Buy now") }
      .not_to have_enqueued_mail(Mailer, :newsletter_subscription_for_existing_user)

    expect(response.body).to include "lena@example.org"
  end

  it "sends nothing to an address that is not an account" do
    expect { sign_up("guest@example.org") }
      .not_to have_enqueued_mail(Mailer, :newsletter_subscription_for_existing_user)

    expect(UnregisteredNewsletterSubscriber.find_by(email: "guest@example.org")).to be_present
  end
end

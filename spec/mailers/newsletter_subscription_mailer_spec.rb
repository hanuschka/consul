require "rails_helper"

describe NewsletterSubscriptionMailer do
  describe "the confirmation email after signing up without an account" do
    let(:subscriber) { UnregisteredNewsletterSubscriber.create!(email: "guest@example.org") }
    let(:email) do
      described_class.with(unregistered_newsletter_subscriber: subscriber).confirm(subscriber.email)
    end

    def html_of(email)
      email.html_part&.decoded || email.body.decoded
    end

    it "goes to the address that signed up" do
      expect(email.to).to eq ["guest@example.org"]
      expect(email.subject).to eq "Anmeldung zum Newsletter"
    end

    it "contains the link that confirms the subscription" do
      expect(html_of(email))
        .to include "/unregistered_newsletter_subscribers/confirm_subscription/#{subscriber.confirmation_token}"
    end

    it "contains the link that ends the subscription" do
      expect(html_of(email))
        .to include "/unregistered_newsletter_subscribers/unsubscribe/#{subscriber.unsubscribe_token}"
    end
  end
end

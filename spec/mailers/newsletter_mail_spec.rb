require "rails_helper"

describe Mailer do
  describe "the newsletter email" do
    let(:newsletter) do
      create(:newsletter, subject: "Neues aus dem Rathaus", from: "rathaus@example.org",
                          body: "<p>Hallo zusammen</p>")
    end

    def html_of(email)
      email.html_part&.decoded || email.body.decoded
    end

    it "goes to the recipient with the subject, sender and content of the newsletter" do
      email = Mailer.newsletter(newsletter, "lena@example.org")

      expect(email.to).to eq ["lena@example.org"]
      expect(email.from).to eq ["rathaus@example.org"]
      expect(email.subject).to eq "Neues aus dem Rathaus"
      expect(html_of(email)).to include "Hallo zusammen"
    end

    it "gives a recipient with an account a link to the notification settings that works without sign-in" do
      user = create(:user)

      html = html_of(Mailer.newsletter(newsletter, user.email))

      expect(user.reload.subscriptions_token).to be_present
      expect(html).to include "/subscriptions/edit?token=#{user.subscriptions_token}"
    end

    it "gives a subscriber without an account no unsubscribe link" do
      subscriber = UnregisteredNewsletterSubscriber.create!(email: "guest@example.org", confirmed: true)

      html = html_of(Mailer.newsletter(newsletter, subscriber.email))

      expect(html).not_to include subscriber.unsubscribe_token
      expect(html).not_to include "/unregistered_newsletter_subscribers/unsubscribe"
    end

    it "sends a subscriber who later registered to the account settings, not to the unsubscribe link" do
      subscriber = UnregisteredNewsletterSubscriber.create!(email: "lena@example.org", confirmed: true)
      user = create(:user, email: "lena@example.org")

      html = html_of(Mailer.newsletter(newsletter, "lena@example.org"))

      expect(html).to include "/subscriptions/edit?token=#{user.reload.subscriptions_token}"
      expect(html).not_to include subscriber.unsubscribe_token
    end
  end
end

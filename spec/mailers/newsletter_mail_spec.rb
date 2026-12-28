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

      email = Mailer.newsletter(newsletter, user.email)
      html = html_of(email)

      expect(user.reload.subscriptions_token).to be_present
      expect(html).to include "/subscriptions/edit?token=#{user.subscriptions_token}"
      expect(email.text_part.decoded).to include "/subscriptions/edit?token=#{user.subscriptions_token}"
      expect(email["List-Unsubscribe"]).to be_nil
    end

    { "simple" => nil, "advanced" => true }.each do |layout, advanced_newsletter|
      it "gives a subscriber without an account an unsubscribe link in the #{layout} layout" do
        Setting["advanced_newsletter"] = advanced_newsletter
        subscriber = UnregisteredNewsletterSubscriber.create!(email: "guest@example.org", confirmed: true)
        unsubscribe_url = unregistered_newsletter_subscribers_unsubscribe_url(
          unsubscribe_token: subscriber.unsubscribe_token
        )

        email = Mailer.newsletter(newsletter, subscriber.email)

        expect(html_of(email)).to include unsubscribe_url
        expect(email.text_part.decoded).to include("Hallo zusammen").and include(unsubscribe_url)
        expect(email["List-Unsubscribe"].value).to eq "<#{unsubscribe_url}>"
        expect(email["List-Unsubscribe-Post"].value).to eq "List-Unsubscribe=One-Click"
      end
    end

    it "keeps the unsubscribe link while the account with the same address is unconfirmed" do
      subscriber = UnregisteredNewsletterSubscriber.create!(email: "lena@example.org", confirmed: true)
      create(:user, :unconfirmed, email: "lena@example.org")

      html = html_of(Mailer.newsletter(newsletter, "lena@example.org"))

      expect(html).to include subscriber.unsubscribe_token
      expect(html).not_to include "/subscriptions/edit"
    end
  end
end

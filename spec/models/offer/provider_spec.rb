require "rails_helper"

describe Offer::Provider do
  let(:provider) { create(:offer_provider) }

  describe "#logo" do
    def small_picture_for(record)
      record.build_image(user: create(:user)).tap do |image|
        image.attachment.attach(io: file_fixture("logo_header.png").open, filename: "logo_header.png",
                                content_type: "image/png")
      end
    end

    it "is nil without an uploaded file" do
      expect(provider.logo).to be_nil
    end

    it "takes a small picture, which an offer refuses for its height" do
      logo = small_picture_for(provider)

      expect(logo).to be_valid
      expect(small_picture_for(create(:offer))).not_to be_valid

      logo.save!

      expect(provider.reload.logo).to eq logo
    end

    it "is shown in full: the logo style shrinks a picture and never crops it" do
      expect(Image.styles[:logo]).to include(resize: "240x240>")
      expect(Image.styles[:logo]).not_to have_key(:crop)
    end
  end

  describe "#add_email" do
    it "links an existing user right away" do
      user = create(:user, email: "anna@traeger.example")

      provider.add_email(" Anna@Traeger.example ")

      expect(provider.users).to eq [user]
      expect(provider.auto_join_emails).to be_empty
    end

    it "keeps the address of someone who has not registered yet" do
      provider.add_email("ben@traeger.example")

      expect(provider.users).to be_empty
      expect(provider.reload.auto_join_emails).to eq ["ben@traeger.example"]
    end

    it "links the account once it is registered with a stored address" do
      provider.add_email("ben@traeger.example")

      user = create(:user, email: "ben@traeger.example")

      expect(provider.reload.users).to eq [user]
      expect(provider.auto_join_emails).to be_empty
    end
  end

  describe "#remove_email" do
    it "unlinks the account and forgets the stored address" do
      linked = create(:user, email: "anna@traeger.example")
      provider.add_email(linked.email)
      provider.add_email("ben@traeger.example")

      provider.remove_email("ANNA@traeger.example")
      provider.remove_email("ben@traeger.example")

      expect(provider.reload.users).to be_empty
      expect(provider.auto_join_emails).to be_empty
    end
  end

  describe ".for_user" do
    it "finds the providers an account is linked to" do
      user = create(:user)
      provider.add_email(user.email)
      create(:offer_provider)

      expect(Offer::Provider.for_user(user)).to eq [provider]
    end

    it "ignores accounts that are not confirmed yet" do
      user = create(:user, :unconfirmed)
      provider.add_email(user.email)

      expect(Offer::Provider.for_user(user)).to be_empty
    end
  end

  it "cannot be deleted while it still has offers" do
    create(:offer, provider: provider)

    expect(provider.destroy).to be false
    expect(provider.errors[:base]).to be_present
  end

  describe ".send_due_reminders" do
    include ActiveJob::TestHelper

    let!(:provider) { create(:offer_provider, created_at: Time.zone.local(2026, 11, 1)) }
    let!(:account) { create(:user).tap { |user| provider.add_email(user.email) } }

    before { create(:offer, provider: provider) }

    it "reminds each provider exactly once per quarter" do
      travel_to(Time.zone.local(2026, 12, 15)) do
        expect { Offer::Provider.send_due_reminders("quarterly") }.not_to have_enqueued_mail
      end

      travel_to(Time.zone.local(2027, 1, 1, 8)) do
        expect { Offer::Provider.send_due_reminders("quarterly") }
          .to have_enqueued_mail(OfferMailer, :provider_reminder).with(provider, account).once
      end

      travel_to(Time.zone.local(2027, 2, 20, 8)) do
        expect { Offer::Provider.send_due_reminders("quarterly") }.not_to have_enqueued_mail
      end

      travel_to(Time.zone.local(2027, 4, 2, 8)) do
        expect { Offer::Provider.send_due_reminders("quarterly") }
          .to have_enqueued_mail(OfferMailer, :provider_reminder).once
      end
    end

    it "writes only to confirmed accounts" do
      provider.add_email(create(:user, :unconfirmed).email)
      provider.add_email("pending@traeger.example")

      travel_to(Time.zone.local(2027, 1, 1, 8)) do
        expect { Offer::Provider.send_due_reminders("quarterly") }
          .to have_enqueued_mail(OfferMailer, :provider_reminder).with(provider, account).once
      end
    end

    it "skips providers without offers and sends nothing while reminders are off" do
      create(:offer_provider, created_at: Time.zone.local(2026, 11, 1))
        .add_email(create(:user).email)

      travel_to(Time.zone.local(2027, 1, 1, 8)) do
        expect { Offer::Provider.send_due_reminders("off") }.not_to have_enqueued_mail
        expect { Offer::Provider.send_due_reminders("quarterly") }
          .to have_enqueued_mail(OfferMailer, :provider_reminder).once
      end
    end
  end
end

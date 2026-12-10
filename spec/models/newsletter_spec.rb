require "rails_helper"

describe Newsletter do
  def group_of(*users)
    group = create(:recipient_group)
    create(:recipient_group_filter, recipient_group: group, kind: "manual_users",
                                    params: { "user_ids" => users.map(&:id) })
    group
  end

  def group_of_all_subscribers
    group = create(:recipient_group)
    create(:recipient_group_filter, recipient_group: group, params: { "include_unregistered" => true })
    group
  end

  def agreed_to_newsletter(user)
    user.update_column(:newsletter, true)
    user
  end

  describe "validations" do
    it "needs a subject, a sender and a recipient group" do
      newsletter = Newsletter.new

      expect(newsletter).not_to be_valid
      expect(newsletter.errors.attribute_names).to include(:subject, :from, :recipient_group_id)
    end

    it "rejects a sender that is not an email address" do
      expect(build(:newsletter, from: "rathaus")).not_to be_valid
    end

    it "can be created without content" do
      expect(build(:newsletter, body: nil)).to be_valid
    end

    it "needs a body or content blocks once it is saved" do
      newsletter = create(:newsletter)

      expect(newsletter).not_to be_valid

      create(:site_customization_content_block, newsletter: newsletter)

      expect(newsletter).to be_valid
    end
  end

  describe "#list_of_recipient_emails" do
    let(:agreed) { agreed_to_newsletter(create(:user, email: "agreed@example.org")) }
    let(:silent) { create(:user, email: "silent@example.org") }

    it "only reaches group members who agreed to the newsletter" do
      newsletter = create(:newsletter, recipient_group: group_of(agreed, silent))

      expect(newsletter.list_of_recipient_emails).to eq ["agreed@example.org"]
    end

    it "reaches every group member when the opt-out switch is off" do
      newsletter = create(:newsletter, recipient_group: group_of(agreed, silent),
                                       respect_newsletter_optout: false)

      expect(newsletter.list_of_recipient_emails)
        .to contain_exactly("agreed@example.org", "silent@example.org")
    end

    it "is empty for a group without members" do
      expect(create(:newsletter).list_of_recipient_emails).to eq []
    end

    it "reaches every active subscriber of a projekt through the projekt's group, agreed or not" do
      projekt = create(:projekt)
      former = create(:user)
      ProjektSubscription.follow!(user: silent, projekt: projekt)
      ProjektSubscription.follow!(user: former, projekt: projekt)
      ProjektSubscription.unfollow!(user: former, projekt: projekt)

      newsletter = create(:newsletter, recipient_group: RecipientGroup.find_by!(projekt_id: projekt.id))

      expect(newsletter.list_of_recipient_emails).to eq ["silent@example.org"]
    end

    it "reaches a confirmed subscriber without an account" do
      UnregisteredNewsletterSubscriber.create!(email: "guest@example.org", confirmed: true)

      newsletter = create(:newsletter, recipient_group: group_of_all_subscribers)

      expect(newsletter.list_of_recipient_emails).to eq ["guest@example.org"]
    end

    it "stops reaching a subscriber without an account who later registered and switched it off there" do
      UnregisteredNewsletterSubscriber.create!(email: "silent@example.org", confirmed: true)
      newsletter = create(:newsletter, recipient_group: group_of_all_subscribers)

      expect(silent.newsletter).to be true

      silent.update!(newsletter: false)

      expect(newsletter.list_of_recipient_emails).to eq []
    end

    context "with the old group of all newsletter subscribers" do
      let(:group) do
        create(:recipient_group, origin_class_name: "User", access_method: "all_newsletter_subscriber_ids")
      end

      before do
        UnregisteredNewsletterSubscriber.create!(email: "guest@example.org", confirmed: true)
        UnregisteredNewsletterSubscriber.create!(email: "pending@example.org", confirmed: false)
      end

      it "leaves out subscribers without an account who never confirmed" do
        newsletter = create(:newsletter, recipient_group: group)

        expect(newsletter.list_of_recipient_emails).to eq ["guest@example.org"]
      end

      it "leaves out those who never confirmed even when the opt-out switch is off" do
        newsletter = create(:newsletter, recipient_group: group, respect_newsletter_optout: false)

        expect(newsletter.list_of_recipient_emails).to contain_exactly("guest@example.org")
      end

      it "lists an address from an account only once, in lower case" do
        agreed_to_newsletter(create(:user)).update_column(:email, "Guest@Example.org")

        newsletter = create(:newsletter, recipient_group: group)

        expect(newsletter.list_of_recipient_emails).to eq ["guest@example.org"]
      end

      it "refuses a second sign-up with the same address in other capitals" do
        duplicate = UnregisteredNewsletterSubscriber.new(email: "Guest@Example.org", confirmed: true)

        expect(duplicate).not_to be_valid

        newsletter = create(:newsletter, recipient_group: group)

        expect(newsletter.list_of_recipient_emails).to eq ["guest@example.org"]
      end
    end
  end

  describe "#deliver" do
    let(:first) { create(:user, email: "first@example.org") }
    let(:second) { create(:user, email: "second@example.org") }
    let(:newsletter) do
      create(:newsletter, body: "<p>Hallo</p>", recipient_group: group_of(first, second),
                          respect_newsletter_optout: false)
    end

    it "sends one email to every recipient and logs each of them" do
      expect { newsletter.deliver }.to change { ActionMailer::Base.deliveries.count }.by(2)

      expect(ActionMailer::Base.deliveries.last(2).flat_map(&:to))
        .to contain_exactly("first@example.org", "second@example.org")
      expect(newsletter.activities.count).to eq 2
    end

    it "skips an address without a domain ending" do
      UnregisteredNewsletterSubscriber.create!(email: "guest@intranet", confirmed: true)
      newsletter = create(:newsletter, body: "<p>Hallo</p>", recipient_group: group_of_all_subscribers)

      expect(newsletter.list_of_recipient_emails).to eq ["guest@intranet"]
      expect { newsletter.deliver }.not_to change { ActionMailer::Base.deliveries.count }
      expect(newsletter.activities.count).to eq 0
    end

    it "works in packages of 10,000 addresses, 20 minutes apart" do
      expect(newsletter.batch_size).to eq 10000
      expect(newsletter.batch_interval).to eq 20.minutes
    end

    it "schedules each package one interval after the one before", :delay_jobs do
      allow(newsletter).to receive(:batch_size).and_return(1)

      freeze_time do
        expect { newsletter.deliver }.to change { Delayed::Job.count }.by(2)

        run_times = Delayed::Job.order(:id).last(2).map(&:run_at)

        expect(run_times.first).to be_within(1.second).of(Time.current)
        expect(run_times.last).to be_within(1.second).of(20.minutes.from_now)
      end
    end
  end

  describe "content" do
    it "is a draft until it has been sent" do
      newsletter = create(:newsletter, body: "<p>Hallo</p>")

      expect(newsletter).to be_draft

      newsletter.update!(sent_at: Time.current)

      expect(newsletter).not_to be_draft
    end

    it "builds the email from the content blocks while it is a draft" do
      newsletter = create(:newsletter)
      create(:site_customization_content_block, newsletter: newsletter, body: "<p>Aus dem Block</p>")

      expect(newsletter.email_safe_body).to include "<p>Aus dem Block</p>"
    end

    it "freezes the content blocks into the body" do
      newsletter = create(:newsletter)
      create(:site_customization_content_block, newsletter: newsletter, body: "<p>Erster Block</p>")
      create(:site_customization_content_block, newsletter: newsletter, body: "<p>Zweiter Block</p>")

      newsletter.snapshot_content_blocks_to_body!

      expect(newsletter.reload.body).to include "<p>Erster Block</p>"
      expect(newsletter.body).to include "<p>Zweiter Block</p>"
    end

    it "uses the frozen body once it has been sent, whatever happens to the blocks later" do
      newsletter = create(:newsletter)
      block = create(:site_customization_content_block, newsletter: newsletter, body: "<p>Gesendet</p>")
      newsletter.snapshot_content_blocks_to_body!
      newsletter.update!(sent_at: Time.current)

      block.update!(body: "<p>Nachträglich</p>")

      expect(newsletter.reload.email_safe_body).to include "<p>Gesendet</p>"
      expect(newsletter.email_safe_body).not_to include "Nachträglich"
    end

    it "turns relative links and image paths into full addresses of the platform" do
      set_setting("url", "https://beteiligung.example")
      newsletter = create(:newsletter, body: '<p><a href="/projekte">Projekte</a><img src="/bild.png"></p>')

      expect(newsletter.email_safe_body).to include 'href="https://beteiligung.example/projekte"'
      expect(newsletter.email_safe_body).to include 'src="https://beteiligung.example/bild.png"'
    end

    it "leaves full addresses as they are" do
      set_setting("url", "https://beteiligung.example")
      newsletter = create(:newsletter, body: '<p><a href="https://rathaus.example/termine">Termine</a></p>')

      expect(newsletter.email_safe_body).to include 'href="https://rathaus.example/termine"'
    end
  end
end

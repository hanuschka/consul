require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

describe "Emails after a user is checked against the register again" do
  include ActiveJob::TestHelper

  let(:person) do
    { first_name: "Erika", last_name: "Muster", date_of_birth: Date.new(1980, 5, 1),
      city_name: "Siegburg", plz: "53721", street_name: "Hauptstraße", street_number: "5" }
  end

  # the accounts are created first, so that creating them does not ask the register already
  def register_answers(found:)
    set_setting("feature.melderegister", "active")
    allow_any_instance_of(RemoteCensusApi).to receive(:call)
      .and_return(instance_double(RemoteCensusApi::Response, valid?: found))
  end

  def no_reverification_mail
    not_have_enqueued_mail(NotificationServiceMailer, :user_reverification_failed)
      .and not_have_enqueued_mail(NotificationServiceMailer, :user_reverification_succeeded)
  end

  describe "User#reverify!" do
    it "tells a verified user whom the register no longer finds that the verification was removed" do
      user = create(:user, :verified, **person)
      register_answers(found: false)

      expect { user.reverify! }
        .to have_enqueued_mail(NotificationServiceMailer, :user_reverification_failed).with(user.id)

      expect(user.reload.verified_at).to be_nil
    end

    it "tells an unverified user whom the register now finds that the account is verified" do
      user = create(:user, **person)
      register_answers(found: true)

      expect { user.reverify! }
        .to have_enqueued_mail(NotificationServiceMailer, :user_reverification_succeeded).with(user.id)

      expect(user.reload.verified_at).to be_present
    end

    it "sends nothing when a verified user is found again" do
      user = create(:user, :verified, **person)
      register_answers(found: true)

      expect { user.reverify! }.to no_reverification_mail

      expect(user.reload.verified_at).to be_present
    end

    it "sends nothing when an unverified user is still not found" do
      user = create(:user, **person)
      register_answers(found: false)

      expect { user.reverify! }.to no_reverification_mail

      expect(user.reload.verified_at).to be_nil
    end

    it "sends nothing for an organisation and leaves it verified" do
      user = create(:user, :verified, **person)
      Organization.create!(user: user, name: "Heimatverein Musterstadt", responsible_name: "Erika Muster")
      user.reload
      register_answers(found: false)

      expect { user.reverify! }.to no_reverification_mail

      expect(user.reload.verified_at).to be_present
    end
  end

  describe "the nightly task maintenance:reverify_users" do
    let(:task) { Rake::Task["maintenance:reverify_users"] }

    before do
      task.reenable
      allow_any_instance_of(VerificationServices::UsersReverifier).to receive(:sleep)
    end

    def due_user(**attributes)
      create(:user, :verified, **person, **attributes).tap do |user|
        user.update_columns(verified_at: 7.months.ago, reverify: true)
      end
    end

    it "mails a user whose verification is due and whom the register no longer finds" do
      user = due_user
      register_answers(found: false)

      expect { task.invoke }
        .to have_enqueued_mail(NotificationServiceMailer, :user_reverification_failed).with(user.id)

      expect(user.reload.verified_at).to be_nil
    end

    it "checks the users only five minutes later, in a background job", :delay_jobs do
      user = due_user
      register_answers(found: false)

      expect { task.invoke }.to change { Delayed::Job.count }.by(1)
        .and not_have_enqueued_mail(NotificationServiceMailer, :user_reverification_failed)

      expect(Delayed::Job.last.run_at).to be_within(1.minute).of(5.minutes.from_now)
      expect(user.reload.verified_at).to be_present
    end

    it "sends nothing to users verified less than six months ago" do
      user = create(:user, :verified, **person).tap { |fresh| fresh.update_columns(reverify: true) }
      register_answers(found: false)

      expect { task.invoke }.to no_reverification_mail

      expect(user.reload.verified_at).to be_present
    end

    it "sends nothing to users who are not marked to be checked again" do
      user = due_user.tap { |not_marked| not_marked.update_columns(reverify: false) }
      register_answers(found: false)

      expect { task.invoke }.to no_reverification_mail

      expect(user.reload.verified_at).to be_present
    end

    it "sends nothing while the register is switched off" do
      user = due_user
      allow_any_instance_of(RemoteCensusApi).to receive(:call).and_raise("the register must not be asked")

      expect { task.invoke }.to no_reverification_mail

      expect(user.reload.verified_at).to be_present
    end
  end
end

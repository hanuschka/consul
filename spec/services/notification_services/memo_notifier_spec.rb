require "rails_helper"

describe NotificationServices::MemoNotifier do
  include ActiveJob::TestHelper

  let(:author) { create(:administrator).user }
  let(:projekt) { create(:projekt) }
  let(:proposal) { create(:proposal, projekt_phase: create(:proposal_phase, projekt: projekt)) }
  let!(:memo) { Memo.create!(memoable: proposal, user: author, text: "Please check until Friday") }

  def notify(note = memo)
    described_class.call(note.id)
  end

  def mail_to(user, note = memo)
    have_enqueued_mail(NotificationServiceMailer, :memo).with(note.id, user.id)
  end

  def projekt_manager_of(projekt, *permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  describe "administrators" do
    it "mails every administrator, there is no switch for this email" do
      administrator = create(:administrator).user

      expect { notify }.to mail_to(administrator)
    end

    it "does not mail the author of the note" do
      expect { notify }.not_to mail_to(author)
    end

    it "does not mail administrators whose account is not confirmed" do
      unconfirmed = create(:administrator).user
      unconfirmed.update_column(:confirmed_at, nil)

      expect { notify }.not_to mail_to(unconfirmed)
    end

    it "does not mail plain users" do
      user = create(:user)

      expect { notify }.not_to mail_to(user)
    end
  end

  describe "projekt managers" do
    it "mails the managers of the note's projekt who may get notifications" do
      manager = projekt_manager_of(projekt, :get_notifications)

      expect { notify }.to mail_to(manager)
    end

    it "does not mail managers without the permission to get notifications" do
      manager = projekt_manager_of(projekt, :manage)

      expect { notify }.not_to mail_to(manager)
    end

    it "does not mail managers of another projekt" do
      manager = projekt_manager_of(create(:projekt), :get_notifications)

      expect { notify }.not_to mail_to(manager)
    end
  end

  describe "a note on an Anliegen" do
    let(:officer) { create(:deficiency_report_officer) }
    let(:report) { create(:deficiency_report, responsible: officer) }
    let!(:report_memo) { Memo.create!(memoable: report, user: author, text: "Site visit needed") }

    it "mails the responsible officer" do
      expect { notify(report_memo) }.to mail_to(officer.user, report_memo)
    end

    it "does not mail officers who are not responsible for the Anliegen" do
      other_officer = create(:deficiency_report_officer)

      expect { notify(report_memo) }.not_to mail_to(other_officer.user, report_memo)
    end
  end

  describe "a note on a Vorhaben" do
    let(:officer) { create(:municipal_plan_officer) }
    let(:plan) { create(:municipal_plan, :published, responsible: officer) }
    let!(:plan_memo) { Memo.create!(memoable: plan, user: author, text: "Budget still open") }

    it "mails the responsible officer" do
      expect { notify(plan_memo) }.to mail_to(officer.user, plan_memo)
    end

    it "does not mail officers who are not responsible for the Vorhaben" do
      other_officer = create(:municipal_plan_officer)

      expect { notify(plan_memo) }.not_to mail_to(other_officer.user, plan_memo)
    end
  end

  it "mails a user with several roles only once" do
    user = create(:administrator).user
    manager = create(:projekt_manager, user: user)
    create(:projekt_manager_assignment, :get_notifications, projekt: projekt, projekt_manager: manager)

    expect { notify }.to mail_to(user).once
  end

  # pins today's behaviour: nothing stops a second run for the same note
  it "mails again when it is triggered a second time" do
    administrator = create(:administrator).user

    expect { 2.times { notify } }.to mail_to(administrator).twice
  end

  it "records a notification and an email activity for each user and stamps the note" do
    administrator = create(:administrator).user

    notify

    expect(Notification.where(user: administrator, notifiable: memo)).to exist
    expect(Activity.where(user: administrator, action: "email", actionable: memo)).to exist
    expect(memo.reload.last_notification_sent_at).to be_present
  end
end

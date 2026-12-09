require "rails_helper"

describe NotificationServices::NewProjektMilestoneNotifier do
  include ActiveJob::TestHelper

  let(:projekt) { create(:projekt) }
  let(:milestone) do
    create(:notification_milestone,
           milestoneable: create(:notification_milestone_phase, projekt: projekt))
  end
  let(:resource) { milestone }
  let(:mail_action) { :new_projekt_milestone }

  def notify
    described_class.call(milestone.id)
  end

  it_behaves_like "a notifier of the projekt's subscribers"

  it "notifies about the projekt phase and logs the milestone as the emailed resource" do
    subscriber = create(:user)
    ProjektSubscription.follow!(user: subscriber, projekt: projekt)

    notify

    expect(Notification.where(user: subscriber, notifiable: milestone.milestoneable)).to exist
    expect(Activity.where(user: subscriber, action: "email", actionable: milestone)).to exist
  end

  it "mails nobody when the milestone does not belong to a milestone phase" do
    ProjektSubscription.follow!(user: create(:user), projekt: projekt)
    other_phase = create(:notification_event_phase, projekt: projekt)
    other_milestone = create(:notification_milestone, milestoneable: other_phase)

    expect { described_class.call(other_milestone.id) }
      .not_to have_enqueued_mail(NotificationServiceMailer, :new_projekt_milestone)
  end
end

require "rails_helper"

describe NotificationServices::NewPollNotifier do
  include ActiveJob::TestHelper

  let(:projekt) { create(:projekt) }
  let(:poll) { create(:poll, projekt_phase: create(:voting_phase, projekt: projekt)) }
  let(:resource) { poll }
  let(:mail_action) { :new_poll }

  def notify
    described_class.call(poll.id)
  end

  it_behaves_like "a notifier of the projekt's subscribers"

  it "mails nobody when the poll has no projekt phase" do
    ProjektSubscription.follow!(user: create(:user), projekt: projekt)
    poll.update_column(:projekt_phase_id, nil)

    expect { notify }.not_to have_enqueued_mail(NotificationServiceMailer, :new_poll)
  end
end

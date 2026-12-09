require "rails_helper"

describe NotificationServices::ProjektArgumentsNotifier do
  include ActiveJob::TestHelper

  let(:projekt) { create(:projekt) }
  let(:phase) { create(:notification_argument_phase, projekt: projekt) }
  let(:resource) { phase }
  let(:mail_action) { :projekt_arguments }

  def notify
    described_class.call(phase.id)
  end

  context "when the phase has arguments" do
    before { create(:adm_projekt_argument, projekt_phase: phase) }

    it_behaves_like "a notifier of the projekt's subscribers"
  end

  it "mails nobody while the phase has no arguments" do
    ProjektSubscription.follow!(user: create(:user), projekt: projekt)

    expect { notify }.not_to have_enqueued_mail(NotificationServiceMailer, :projekt_arguments)
  end
end

require "rails_helper"

describe NotificationServices::ProjektQuestionsNotifier do
  include ActiveJob::TestHelper

  let(:projekt) { create(:projekt) }
  let(:phase) { create(:notification_question_phase, projekt: projekt) }
  let(:resource) { phase }
  let(:mail_action) { :projekt_questions }

  def notify
    described_class.call(phase.id)
  end

  context "when the phase has questions" do
    before { create(:adm_projekt_question, projekt_phase: phase) }

    it_behaves_like "a notifier of the projekt's subscribers"
  end

  it "mails nobody while the phase has no questions" do
    ProjektSubscription.follow!(user: create(:user), projekt: projekt)

    expect { notify }.not_to have_enqueued_mail(NotificationServiceMailer, :projekt_questions)
  end
end

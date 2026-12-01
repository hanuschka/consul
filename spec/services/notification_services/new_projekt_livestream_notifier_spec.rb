require "rails_helper"

describe NotificationServices::NewProjektLivestreamNotifier do
  let(:projekt) { create(:projekt) }
  let(:livestream) do
    create(:notification_livestream, projekt_phase: create(:notification_livestream_phase, projekt: projekt))
  end
  let(:resource) { livestream }
  let(:mail_action) { :new_projekt_livestream }

  def notify
    described_class.call(livestream.id)
  end

  it_behaves_like "a notifier of the projekt's subscribers"
end

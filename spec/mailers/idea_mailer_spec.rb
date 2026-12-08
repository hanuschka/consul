require "rails_helper"

describe IdeaMailer do
  describe "#notify_officer" do
    let(:officer_user) { create(:user, email: "sachbearbeiter@example.org") }
    let(:officer) { Idea::Officer.create!(user: officer_user) }
    let(:idea) { create(:idea, title: "Mehr Bänke im Park") }
    let(:mail) { described_class.notify_officer(idea, officer) }

    it "goes to the officer" do
      expect(mail.to).to eq ["sachbearbeiter@example.org"]
    end

    it "names the idea in the subject" do
      expect(mail.subject).to eq I18n.t("custom.ideas.mailers.notify_officer.subject",
                                        identifier: "#{idea.id}: Mehr Bänke im Park",
                                        locale: officer_user.locale)
    end

    it "shortens a long idea title in the subject to 50 characters" do
      idea.update!(title: "x" * 80)

      expect(mail.subject).to include "#{idea.id}: #{"x" * 50}"
      expect(mail.subject).not_to include "x" * 51
    end

    it "greets the officer and links to the idea" do
      body = mail.body.decoded

      expect(body).to include "#{officer_user.recipient_greeting},"
      expect(body).to include "Mehr Bänke im Park"
      expect(body).to include Rails.application.routes.url_helpers.idea_path(idea)
    end

    it "sends nothing without an idea" do
      mail = described_class.notify_officer(nil, officer)

      expect(mail.message).to be_a ActionMailer::Base::NullMail
    end

    it "sends nothing without an officer" do
      mail = described_class.notify_officer(idea, nil)

      expect(mail.message).to be_a ActionMailer::Base::NullMail
    end
  end
end

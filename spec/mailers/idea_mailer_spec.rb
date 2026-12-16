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

  describe "#notify_author_about_official_answer" do
    let(:author) { create(:user, email: "anna@consul.dev") }
    let(:idea) { create(:idea, author: author, title: "Mehr Bänke im Park", official_answer: "<p>Wir bauen sie</p>") }
    let(:mail) { described_class.notify_author_about_official_answer(idea) }

    def html_of(mail)
      (mail.html_part || mail).body.decoded.dup.force_encoding(Encoding::UTF_8)
    end

    it "sends the answer and the link to the idea to its author" do
      expect(mail.to).to eq ["anna@consul.dev"]
      expect(mail.subject).to eq I18n.t(
        "custom.ideas.mailers.notify_author_about_official_answer.subject",
        locale: author.locale
      )
      expect(html_of(mail)).to include("Wir bauen sie")
      expect(html_of(mail)).to include(Rails.application.routes.url_helpers.idea_path(idea))
    end

    it "uses the administrators' subject and body with the variables filled in" do
      SiteCustomization::EmailTemplate.create!(
        mailer_class: "IdeaMailer",
        mailer_action: "notify_author_about_official_answer",
        locale: author.locale,
        subject: "Antwort zu {{ idea_title }}",
        body: "<p>{{ official_answer }} {{ idea_url }}</p>"
      )

      expect(mail.subject).to eq "Antwort zu Mehr Bänke im Park"
      expect(html_of(mail)).to include("Wir bauen sie")
      expect(html_of(mail)).to include(Rails.application.routes.url_helpers.idea_path(idea))
    end

    it "sends the answer of another language when the author's language has none" do
      idea.update!(official_answer: "")
      Globalize.with_locale(:de) do
        idea.update!(title: "Bänke", description: "Im Park", official_answer: "<p>Wird gebaut</p>")
      end
      author.update_columns(locale: "en")

      expect(html_of(mail)).to include("Wird gebaut")
    end

    it "is not delivered to an @example.com address" do
      author.update_columns(email: "anna@example.com")

      expect { mail.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end
end

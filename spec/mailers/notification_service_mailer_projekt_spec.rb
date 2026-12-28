require "rails_helper"

describe NotificationServiceMailer, "projekt mails" do
  let(:helpers) { Rails.application.routes.url_helpers }
  let(:user) { create(:user, email: "buerger@example.org") }
  let(:projekt) { create(:projekt, name: "Neuer Marktplatz") }

  def default_subject(action, **options)
    I18n.t("custom.notification_service_mailers.#{action}.subject", locale: user.locale, **options)
  end

  def phase_link(phase)
    helpers.page_path(phase.projekt.page.slug, projekt_phase_id: phase.id)
  end

  # Read after the mail is rendered: rendering gives the account its key.
  def unfollow_link
    helpers.edit_subscriptions_path(token: user.reload.subscriptions_token)
  end

  def customize(action, phase, subject: "Custom subject")
    SiteCustomization::EmailTemplate.create!(
      projekt_phase: phase,
      mailer_class: "NotificationServiceMailer",
      mailer_action: action.to_s,
      locale: user.locale,
      subject: subject,
      body: "<p>Custom body {{ phase_url }}</p>"
    )
  end

  shared_examples "a projekt phase mail" do
    it "goes to the user" do
      expect(mail.to).to eq ["buerger@example.org"]
    end

    it "uses the default subject" do
      expect(mail.subject).to eq default_subject(action)
    end

    it "greets the user, links to the phase and lets them unfollow without signing in" do
      body = mail.body.decoded

      expect(body).to include "#{user.recipient_greeting},"
      expect(body).to include phase_link(phase)
      expect(body).to include "#filter-subnav"
      expect(body).to include unfollow_link
    end

    it "uses the customized template of the phase" do
      customize(action, phase)

      expect(mail.subject).to eq "Custom subject"
      expect(mail.body.decoded).to include "Custom body"
      expect(mail.body.decoded).to include phase_link(phase)
    end

    it "ignores a customized template of another phase" do
      customize(action, create(:projekt_phase))

      expect(mail.subject).to eq default_subject(action)
    end

    # pins today's behaviour: a template without a phase never applies to a phase mail
    it "ignores a customized template that belongs to no phase" do
      customize(action, nil)

      expect(mail.subject).to eq default_subject(action)
    end
  end

  describe "#projekt_questions" do
    let(:action) { :projekt_questions }
    let(:phase) { create(:notification_question_phase, projekt: projekt) }
    let(:mail) { described_class.projekt_questions(user.id, phase.id) }

    it_behaves_like "a projekt phase mail"
  end

  describe "#projekt_arguments" do
    let(:action) { :projekt_arguments }
    let(:phase) { create(:notification_argument_phase, projekt: projekt) }
    let(:mail) { described_class.projekt_arguments(user.id, phase.id) }

    it_behaves_like "a projekt phase mail"
  end

  describe "#new_projekt_notification" do
    let(:action) { :new_projekt_notification }
    let(:phase) { create(:notification_projekt_notification_phase, projekt: projekt) }
    let(:projekt_notification) { create(:notification_projekt_notification, projekt_phase: phase) }
    let(:mail) { described_class.new_projekt_notification(user.id, projekt_notification.id) }

    it_behaves_like "a projekt phase mail"
  end

  describe "#new_projekt_event" do
    let(:action) { :new_projekt_event }
    let(:phase) { create(:notification_event_phase, projekt: projekt) }
    let(:projekt_event) { create(:projekt_event, projekt_phase: phase) }
    let(:mail) { described_class.new_projekt_event(user.id, projekt_event.id) }

    def event_link
      helpers.projekt_event_path(projekt_event)
    end

    it "goes to the user" do
      expect(mail.to).to eq ["buerger@example.org"]
    end

    it "uses the default subject" do
      expect(mail.subject).to eq default_subject(action)
    end

    it "greets the user, links to the page of the event and lets them unfollow without signing in" do
      body = mail.body.decoded

      expect(body).to include "#{user.recipient_greeting},"
      expect(body).to include event_link
      expect(body).not_to include "#filter-subnav"
      expect(body).to include unfollow_link
    end

    it "keeps the phase link for a template customized with phase_url" do
      customize(action, phase)

      expect(mail.subject).to eq "Custom subject"
      expect(mail.body.decoded).to include "Custom body"
      expect(mail.body.decoded).to include phase_link(phase)
    end

    it "links to the page of the event in a template customized with event_url" do
      customize(action, phase).update!(body: "<p>Custom body {{ event_url }}</p>")

      expect(mail.body.decoded).to include event_link
    end

    it "ignores a customized template of another phase" do
      customize(action, create(:projekt_phase))

      expect(mail.subject).to eq default_subject(action)
    end
  end

  describe "#new_projekt_livestream" do
    let(:action) { :new_projekt_livestream }
    let(:phase) { create(:notification_livestream_phase, projekt: projekt) }
    let(:livestream) { create(:notification_livestream, projekt_phase: phase) }
    let(:mail) { described_class.new_projekt_livestream(user.id, livestream.id) }

    it_behaves_like "a projekt phase mail"
  end

  describe "#new_projekt_milestone" do
    let(:action) { :new_projekt_milestone }
    let(:phase) { create(:notification_milestone_phase, projekt: projekt) }
    let(:milestone) { create(:notification_milestone, milestoneable: phase) }
    let(:mail) { described_class.new_projekt_milestone(user.id, milestone.id) }

    it_behaves_like "a projekt phase mail"

    it "sends nothing when the milestone does not belong to a projekt phase" do
      milestone = create(:notification_milestone, milestoneable: projekt)

      expect(described_class.new_projekt_milestone(user.id, milestone.id).message)
        .to be_a ActionMailer::Base::NullMail
    end

    # pins today's behaviour: the mailer accepts any phase, only the notifier insists on a milestone phase
    it "sends for a milestone on any other kind of projekt phase" do
      other_phase = create(:notification_event_phase, projekt: projekt)
      milestone = create(:notification_milestone, milestoneable: other_phase)

      mail = described_class.new_projekt_milestone(user.id, milestone.id)

      expect(mail.to).to eq ["buerger@example.org"]
      expect(mail.body.decoded).to include phase_link(other_phase)
    end
  end

  describe "#new_projekt" do
    let(:mail) { described_class.new_projekt(user.id, projekt.id) }

    it "goes to the user" do
      expect(mail.to).to eq ["buerger@example.org"]
    end

    it "names the projekt in the subject" do
      expect(mail.subject).to eq default_subject(:new_projekt, projekt_title: projekt.title)
      expect(mail.subject).to include "Neuer Marktplatz"
    end

    it "greets the user and links to the projekt page by its title" do
      body = mail.body.decoded

      expect(body).to include "#{user.recipient_greeting},"
      expect(body).to include "Neuer Marktplatz"
      expect(body).to include helpers.page_path(projekt.page.slug)
    end
  end
end

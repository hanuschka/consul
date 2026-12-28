require "rails_helper"

describe NotificationServiceMailer, "contribution mails" do
  let(:helpers) { Rails.application.routes.url_helpers }
  let(:user) { create(:user, email: "buerger@example.org") }

  def default_subject(action, **options)
    I18n.t("custom.notification_service_mailers.#{action}.subject", locale: user.locale, **options)
  end

  def customize(action, phase, subject:, body:)
    SiteCustomization::EmailTemplate.create!(
      projekt_phase: phase,
      mailer_class: "NotificationServiceMailer",
      mailer_action: action.to_s,
      locale: user.locale,
      subject: subject,
      body: body
    )
  end

  describe "#new_proposal" do
    let(:proposal) { create(:proposal, title: "Ein Spielplatz am Fluss") }
    let(:mail) { described_class.new_proposal(user.id, proposal.id) }

    it "goes to the user" do
      expect(mail.to).to eq ["buerger@example.org"]
    end

    it "uses the default subject" do
      expect(mail.subject).to eq default_subject(:new_proposal)
    end

    it "greets the user, links to the proposal by its title and to the switches that stop the mail" do
      body = mail.body.decoded

      expect(body).to include "#{user.recipient_greeting},"
      expect(body).to include "Ein Spielplatz am Fluss"
      expect(body).to include helpers.proposal_path(proposal)
      expect(body).to include helpers.account_path(view: "settings")
    end

    it "uses the customized template of the proposal's phase" do
      customize(:new_proposal, proposal.projekt_phase,
                subject: "Neu: {{ proposal_title }}", body: "<p>Mehr unter {{ proposal_url }}</p>")

      expect(mail.subject).to eq "Neu: Ein Spielplatz am Fluss"
      expect(mail.body.decoded).to include helpers.proposal_path(proposal)
    end

    # pins today's behaviour: a template without a phase never applies to a mail of a phase
    it "ignores a customized template that belongs to no phase" do
      customize(:new_proposal, nil, subject: "Global subject", body: "<p>Global body</p>")

      expect(mail.subject).to eq default_subject(:new_proposal)
    end
  end

  describe "#new_debate" do
    let(:debate) { create(:notification_debate, title: "Autofreier Marktplatz") }
    let(:mail) { described_class.new_debate(user.id, debate.id) }

    it "goes to the user" do
      expect(mail.to).to eq ["buerger@example.org"]
    end

    it "uses the default subject" do
      expect(mail.subject).to eq default_subject(:new_debate)
    end

    it "links to the debate by its title" do
      body = mail.body.decoded

      expect(body).to include "#{user.recipient_greeting},"
      expect(body).to include "Autofreier Marktplatz"
      expect(body).to include helpers.debate_path(debate)
    end

    # pins today's behaviour: new_debate is not registered for customization
    it "cannot be customized" do
      expect(SiteCustomization::EmailTemplate::EMAIL_TEMPLATES).not_to have_key "NotificationServiceMailer#new_debate"
    end
  end

  describe "#new_poll" do
    let(:poll) { create(:poll, name: "Neue Umfrage zur Verkehrsfuehrung") }
    let(:mail) { described_class.new_poll(user.id, poll.id) }

    it "goes to the user" do
      expect(mail.to).to eq ["buerger@example.org"]
    end

    it "uses the default subject" do
      expect(mail.subject).to eq default_subject(:new_poll)
    end

    it "links to the poll by its name and lets the follower unfollow without signing in" do
      body = mail.body.decoded

      expect(body).to include "#{user.recipient_greeting},"
      expect(body).to include "Neue Umfrage zur Verkehrsfuehrung"
      expect(body).to include helpers.poll_path(poll)
      expect(body).to include helpers.edit_subscriptions_path(token: user.reload.subscriptions_token)
    end

    it "uses the customized template of the poll's phase" do
      customize(:new_poll, poll.projekt_phase,
                subject: "Abstimmen: {{ poll_title }}", body: "<p>{{ poll_url }}</p>")

      expect(mail.subject).to eq "Abstimmen: Neue Umfrage zur Verkehrsfuehrung"
      expect(mail.body.decoded).to include helpers.poll_path(poll)
    end
  end

  describe "#new_comment" do
    let(:comment) { create(:comment, body: "Ein guter Plan fuer den Platz") }
    let(:mail) { described_class.new_comment(user.id, comment.id) }

    it "goes to the user" do
      expect(mail.to).to eq ["buerger@example.org"]
    end

    it "uses the default subject" do
      expect(mail.subject).to eq default_subject(:new_comment)
    end

    it "shows the start of the comment and links to it" do
      body = mail.body.decoded

      expect(body).to include "#{user.recipient_greeting},"
      expect(body).to include "Ein guter Plan fuer den Platz"
      expect(body).to include helpers.comment_path(comment)
    end

    it "uses the customized template of the phase the comment is on" do
      customize(:new_comment, comment.commentable,
                subject: "Kommentar: {{ comment_body }}", body: "<p>{{ comment_url }}</p>")

      expect(mail.subject).to eq "Kommentar: Ein guter Plan fuer den Platz"
      expect(mail.body.decoded).to include helpers.comment_path(comment)
    end

    it "uses the template without a phase for a comment that is not on a phase" do
      comment = create(:comment, commentable: create(:proposal), body: "Tolle Idee")
      customize(:new_comment, nil, subject: "Global subject", body: "<p>Global body</p>")

      expect(described_class.new_comment(user.id, comment.id).subject).to eq "Global subject"
    end
  end

  describe "#new_budget_investment" do
    let(:projekt) { create(:projekt, name: "Buergerhaushalt") }
    let(:budget) { create(:budget, :with_heading, projekt_phase: create(:budget_phase, projekt: projekt)) }
    let(:investment) { create(:budget_investment, heading: budget.heading, title: "Eine neue Rutsche") }
    let(:mail) { described_class.new_budget_investment(user.id, investment.id) }

    it "goes to the user" do
      expect(mail.to).to eq ["buerger@example.org"]
    end

    it "uses the default subject" do
      expect(mail.subject).to eq default_subject(:new_budget_investment)
    end

    it "links to the investment and to the projekt page" do
      body = mail.body.decoded

      expect(body).to include "#{user.recipient_greeting},"
      expect(body).to include "Eine neue Rutsche"
      expect(body).to include helpers.budget_investment_path(budget, investment)
      expect(body).to include helpers.page_path(projekt.page.slug)
    end

    it "uses the customized template of the budget's phase" do
      customize(:new_budget_investment, budget.projekt_phase,
                subject: "Neuer Vorschlag: {{ investment_title }}",
                body: "<p>{{ projekt_title }}: {{ investment_url }}</p>")

      expect(mail.subject).to eq "Neuer Vorschlag: Eine neue Rutsche"
      expect(mail.body.decoded).to include "Buergerhaushalt"
      expect(mail.body.decoded).to include helpers.budget_investment_path(budget, investment)
    end
  end

  describe "#new_proposal_notification" do
    let(:proposal) { create(:proposal, title: "Ein Spielplatz am Fluss") }
    let(:notification) do
      create(:notification_proposal_notification, proposal: proposal, title: "Neuer Termin",
                                                  body: "Das Treffen findet am Donnerstag statt.")
    end
    let(:mail) { described_class.new_proposal_notification(user.id, notification.id) }

    it "goes to the user" do
      expect(mail.to).to eq ["buerger@example.org"]
    end

    it "names the proposal in the subject" do
      expect(mail.subject).to eq default_subject(:new_proposal_notification, proposal_title: proposal.title)
      expect(mail.subject).to include "Ein Spielplatz am Fluss"
    end

    it "shows the notification and links to the proposal" do
      body = mail.body.decoded

      expect(body).to include "Neuer Termin"
      expect(body).to include "Das Treffen findet am Donnerstag statt."
      expect(body).to include helpers.proposal_path(proposal)
    end
  end

  describe "#new_topic" do
    let(:topic) { create(:notification_topic, title: "Ideen fuer den Spielplatz") }
    let(:mail) { described_class.new_topic(user.id, topic.community.id, topic.id) }

    it "goes to the user" do
      expect(mail.to).to eq ["buerger@example.org"]
    end

    it "uses the default subject" do
      expect(mail.subject).to eq default_subject(:new_topic)
    end

    it "links to the topic in its community by its title" do
      body = mail.body.decoded

      expect(body).to include "Ideen fuer den Spielplatz"
      expect(body).to include helpers.community_topic_path(topic.community, topic)
    end
  end
end

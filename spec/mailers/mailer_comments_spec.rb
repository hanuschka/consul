require "rails_helper"

describe Mailer do
  def html_of(email)
    (email.html_part || email).body.decoded.dup.force_encoding(Encoding::UTF_8)
  end

  def customize(action, subject: nil, body: nil, locale: I18n.default_locale)
    SiteCustomization::EmailTemplate.create!(
      projekt_phase: nil, mailer_class: "Mailer", mailer_action: action,
      locale: locale, subject: subject, body: body
    )
  end

  describe "#comment" do
    let(:author) { create(:user, username: "Anna") }
    let(:commenter) { create(:user, username: "Ben") }
    let(:proposal) { create(:proposal, author: author, title: "Mehr Baenke im Park") }
    let(:comment) { create(:comment, commentable: proposal, user: commenter, body: "Gute Idee") }
    let(:email) { Mailer.comment(comment) }

    it "goes to the author of the commented resource" do
      expect(email.to).to eq [author.email]
    end

    it "has the default subject" do
      subject = I18n.t("mailers.comment.subject",
                       commentable: I18n.t("activerecord.models.proposal", count: 1).downcase)

      expect(email.subject.squish).to eq subject.squish
    end

    it "greets the author and links to the comment" do
      body = html_of(email)

      expect(body).to include(author.recipient_greeting)
      expect(body).to include("/comments/#{comment.id}")
    end

    it "gives the author a subscriptions token for the unsubscribe link" do
      email.body

      expect(author.reload.subscriptions_token).to be_present
    end

    it "uses the administrators' subject and body with the variables filled in" do
      customize("comment",
                subject: "{{ commenter_name }} zu {{ commentable_title }}",
                body: "<p>{{ username }}: {{ comment_body }} {{ commentable_url }}</p>")

      expect(email.subject).to eq "Ben zu Mehr Baenke im Park"
      expect(html_of(email)).to include("Anna: Gute Idee")
      expect(html_of(email)).to include("/proposals/#{proposal.to_param}")
    end

    it "shortens a long comment in the customized body to 200 characters" do
      comment.update!(body: "x" * 300)
      customize("comment", body: "<p>{{ comment_body }}</p>")

      expect(html_of(email)).to include("#{"x" * 197}...")
      expect(html_of(email)).not_to include("x" * 198)
    end

    context "when the author reads the platform in German" do
      let(:author) { create(:user, username: "Anna", locale: "de") }

      it "writes the default text in German" do
        expect(email.subject.squish).to eq I18n.t(
          "mailers.comment.subject",
          commentable: I18n.t("activerecord.models.proposal", count: 1, locale: :de).downcase,
          locale: :de
        ).squish
        expect(html_of(email)).to include("Hallo Anna,")
      end

      it "falls back to the template of the default language" do
        customize("comment", subject: "Neuer Kommentar", body: "<p>Default {{ username }}</p>")

        expect(email.subject).to eq "Neuer Kommentar"
        expect(html_of(email)).to include("Default Anna")
      end

      it "prefers the template written for the language of the author" do
        customize("comment", subject: "Default", body: "<p>Default</p>")
        customize("comment", subject: "Neuer Kommentar", body: "<p>Deutsch</p>", locale: "de")

        expect(email.subject).to eq "Neuer Kommentar"
        expect(html_of(email)).to include("Deutsch")
      end
    end

    it "falls back to the default text while the template is empty" do
      customize("comment", subject: "", body: "")

      default_subject = I18n.t("mailers.comment.subject",
                               commentable: I18n.t("activerecord.models.proposal", count: 1).downcase)

      expect(email.subject.squish).to eq default_subject.squish
    end

    it "is not delivered to an @example.com address" do
      author.update_columns(email: "anna@example.com")

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#reply" do
    let(:proposal) { create(:proposal) }
    let(:parent_author) { create(:user, username: "Anna") }
    let(:parent) { create(:comment, commentable: proposal, user: parent_author) }
    let(:reply) { create(:comment, commentable: proposal, parent: parent, body: "Stimme zu") }
    let(:email) { Mailer.reply(reply) }

    it "goes to the author of the comment that was answered" do
      expect(email.to).to eq [parent_author.email]
    end

    it "has the default subject" do
      expect(email.subject).to eq I18n.t("mailers.reply.subject")
    end

    it "greets the recipient and links to the reply" do
      expect(html_of(email)).to include(parent_author.recipient_greeting)
      expect(html_of(email)).to include("/comments/#{reply.id}")
    end

    it "uses the administrators' subject and body with the variables filled in" do
      customize("reply", subject: "Antwort fuer {{ username }}",
                         body: "<p>{{ reply_body }} {{ comment_url }}</p>")

      expect(email.subject).to eq "Antwort fuer Anna"
      expect(html_of(email)).to include("Stimme zu")
      expect(html_of(email)).to include("/comments/#{reply.id}")
    end

    it "is not delivered while the commented resource is gone" do
      allow(reply).to receive(:commentable).and_return(nil)

      expect { Mailer.reply(reply).deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end

    it "is not delivered to an @example.com address" do
      parent_author.update_columns(email: "anna@example.com")

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#direct_message_for_receiver" do
    let(:sender) { create(:user, username: "Ben") }
    let(:receiver) { create(:user, username: "Anna") }
    let(:direct_message) do
      DirectMessage.create!(sender: sender, receiver: receiver, title: "Terminfrage", body: "Haben Sie Zeit?")
    end
    let(:email) { Mailer.direct_message_for_receiver(direct_message) }

    it "goes to the receiver" do
      expect(email.to).to eq [receiver.email]
    end

    it "has the default subject" do
      expect(email.subject).to eq I18n.t("mailers.direct_message_for_receiver.subject")
    end

    it "shows title and text of the message and links to the profile of the sender" do
      body = html_of(email)

      expect(body).to include("Terminfrage", "Haben Sie Zeit?")
      expect(body).to include("/users/#{sender.id}")
    end

    it "uses the administrators' subject and body with the variables filled in" do
      customize("direct_message_for_receiver",
                subject: "{{ sender_name }}: {{ message_title }}",
                body: "<p>{{ message_body }} {{ sender_url }}</p>")

      expect(email.subject).to eq "Ben: Terminfrage"
      expect(html_of(email)).to include("Haben Sie Zeit?")
      expect(html_of(email)).to include("/users/#{sender.id}")
    end

    it "is not delivered to an @example.com address" do
      receiver.update_columns(email: "anna@example.com")

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#direct_message_for_sender" do
    let(:sender) { create(:user, username: "Ben") }
    let(:receiver) { create(:user, username: "Anna") }
    let(:direct_message) do
      DirectMessage.create!(sender: sender, receiver: receiver, title: "Terminfrage", body: "Haben Sie Zeit?")
    end
    let(:email) { Mailer.direct_message_for_sender(direct_message) }

    it "goes to the sender" do
      expect(email.to).to eq [sender.email]
    end

    it "has the default subject" do
      expect(email.subject).to eq I18n.t("mailers.direct_message_for_sender.subject")
    end

    it "names the receiver and repeats the message" do
      body = html_of(email)

      expect(body).to include(receiver.name)
      expect(body).to include("Terminfrage", "Haben Sie Zeit?")
    end

    it "is not delivered to an @example.com address" do
      sender.update_columns(email: "ben@example.com")

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end
end

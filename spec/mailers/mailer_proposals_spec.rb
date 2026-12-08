require "rails_helper"

describe Mailer do
  def html_of(email)
    (email.html_part || email).body.decoded.dup.force_encoding(Encoding::UTF_8)
  end

  def customize(action, projekt_phase: nil, subject: nil, body: nil, locale: I18n.default_locale)
    SiteCustomization::EmailTemplate.create!(
      projekt_phase: projekt_phase, mailer_class: "Mailer", mailer_action: action,
      locale: locale, subject: subject, body: body
    )
  end

  describe "#proposal_created" do
    let(:author) { create(:user, username: "Anna") }
    let(:proposal) { create(:proposal, author: author, title: "Mehr Baenke im Park") }
    let(:email) { Mailer.proposal_created(proposal) }

    it "goes to the author of the proposal" do
      expect(email.to).to eq [author.email]
    end

    it "has the default subject" do
      expect(email.subject).to eq I18n.t("mailers.proposal_created.subject")
    end

    it "greets the author and links to the proposal" do
      body = html_of(email)

      expect(body).to include(author.recipient_greeting)
      expect(body).to include("Mehr Baenke im Park")
      expect(body).to include("/proposals/#{proposal.to_param}")
    end

    it "uses the template customized for the phase of the proposal, with the variables filled in" do
      customize("proposal_created", projekt_phase: proposal.projekt_phase,
                                    subject: "Danke, {{ username }}",
                                    body: "<p>{{ recipient_greeting }}: {{ proposal_title }} {{ proposal_url }}</p>")

      expect(email.subject).to eq "Danke, Anna"
      expect(html_of(email)).to include("#{author.recipient_greeting}: Mehr Baenke im Park")
      expect(html_of(email)).to include("/proposals/#{proposal.to_param}")
    end

    it "ignores a template that has no phase" do
      customize("proposal_created", projekt_phase: nil, subject: "Globale Vorlage", body: "<p>Global</p>")

      expect(email.subject).to eq I18n.t("mailers.proposal_created.subject")
    end

    it "ignores the template of another phase" do
      customize("proposal_created", projekt_phase: create(:projekt_phase), subject: "Andere Phase",
                                    body: "<p>Andere</p>")

      expect(email.subject).to eq I18n.t("mailers.proposal_created.subject")
    end

    it "falls back to the default text while the template is empty" do
      customize("proposal_created", projekt_phase: proposal.projekt_phase, subject: "", body: "")

      expect(email.subject).to eq I18n.t("mailers.proposal_created.subject")
      expect(html_of(email)).to include("Mehr Baenke im Park")
    end

    context "when the author reads the platform in German" do
      let(:author) { create(:user, username: "Anna", locale: "de") }

      it "writes the default text in German" do
        expect(email.subject).to eq I18n.t("mailers.proposal_created.subject", locale: :de)
        expect(html_of(email)).to include("Hallo Anna,")
      end

      it "falls back to the phase template of the default language" do
        customize("proposal_created", projekt_phase: proposal.projekt_phase, subject: "Default {{ username }}",
                                      body: "<p>Default</p>")

        expect(email.subject).to eq "Default Anna"
      end

      it "prefers the phase template written for the language of the author" do
        customize("proposal_created", projekt_phase: proposal.projekt_phase, subject: "Default")
        customize("proposal_created", projekt_phase: proposal.projekt_phase, subject: "Deutsch", locale: "de")

        expect(email.subject).to eq "Deutsch"
      end
    end

    it "is not delivered to an @example.com address" do
      author.update_columns(email: "anna@example.com")

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#proposal_official_answer" do
    let(:author) { create(:user, username: "Anna") }
    let(:proposal) do
      create(:proposal, author: author, title: "Mehr Baenke im Park", official_answer: "Wir pruefen das")
    end
    let(:email) { Mailer.proposal_official_answer(proposal) }

    it "goes to the author of the proposal with the default subject" do
      expect(email.to).to eq [author.email]
      expect(email.subject).to eq I18n.t("mailers.proposal_official_answer.subject")
    end

    it "shows the official answer and links to the proposal" do
      body = html_of(email)

      expect(body).to include("Wir pruefen das")
      expect(body).to include("/proposals/#{proposal.to_param}")
    end

    it "uses the administrators' subject and body with the variables filled in" do
      customize("proposal_official_answer", subject: "Antwort zu {{ proposal_title }}",
                                            body: "<p>{{ official_answer }} {{ proposal_url }}</p>")

      expect(email.subject).to eq "Antwort zu Mehr Baenke im Park"
      expect(html_of(email)).to include("Wir pruefen das")
      expect(html_of(email)).to include("/proposals/#{proposal.to_param}")
    end

    it "is not delivered to an @example.com address" do
      author.update_columns(email: "anna@example.com")

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end
end

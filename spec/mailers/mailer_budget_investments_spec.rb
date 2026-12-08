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

  let(:author) { create(:user, username: "Anna") }
  let(:investment) { create(:budget_investment, author: author, title: "Neuer Spielplatz") }
  let(:phase) { investment.budget.projekt_phase }
  let(:investment_path) { "/budgets/#{investment.budget.to_param}/investments/#{investment.to_param}" }

  %w[budget_investment_created budget_investment_preselected budget_investment_not_preselected].each do |action|
    describe "##{action}" do
      let(:email) { Mailer.public_send(action, investment) }

      it "goes to the author of the investment" do
        expect(email.to).to eq [author.email]
      end

      it "has the default subject" do
        expect(email.subject).to eq I18n.t("mailers.#{action}.subject")
      end

      it "greets the author and links to the investment and the project page" do
        body = html_of(email)

        expect(body).to include(author.recipient_greeting)
        expect(body).to include("Neuer Spielplatz")
        expect(body).to include(investment_path)
        expect(body).to include("/#{investment.projekt.page.slug}")
      end

      it "uses the template customized for the budget phase, with the variables filled in" do
        customize(action, projekt_phase: phase,
                          subject: "{{ projekt_title }}: {{ investment_title }}",
                          body: "<p>{{ recipient_greeting }} {{ investment_url }}</p>")

        expect(email.subject).to eq "#{investment.projekt.name}: Neuer Spielplatz"
        expect(html_of(email)).to include(author.recipient_greeting)
        expect(html_of(email)).to include(investment_path)
      end

      it "ignores a template that has no phase" do
        customize(action, projekt_phase: nil, subject: "Globale Vorlage", body: "<p>Global</p>")

        expect(email.subject).to eq I18n.t("mailers.#{action}.subject")
      end

      it "ignores the template of another phase" do
        customize(action, projekt_phase: create(:projekt_phase), subject: "Andere Phase", body: "<p>Andere</p>")

        expect(email.subject).to eq I18n.t("mailers.#{action}.subject")
      end

      it "falls back to the default text while the template is empty" do
        customize(action, projekt_phase: phase, subject: "", body: "")

        expect(email.subject).to eq I18n.t("mailers.#{action}.subject")
        expect(html_of(email)).to include("Neuer Spielplatz")
      end

      it "falls back to the phase template of the default language for an author reading German" do
        author.update!(locale: "de")
        customize(action, projekt_phase: phase, subject: "Default {{ username }}", body: "<p>Default</p>")

        expect(email.subject).to eq "Default Anna"
      end

      it "prefers the phase template written for the language of the author" do
        author.update!(locale: "de")
        customize(action, projekt_phase: phase, subject: "Default")
        customize(action, projekt_phase: phase, subject: "Deutsch", locale: "de")

        expect(email.subject).to eq "Deutsch"
      end

      it "is not delivered to an @example.com address" do
        author.update_columns(email: "anna@example.com")

        expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
      end
    end
  end
end

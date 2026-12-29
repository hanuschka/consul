require "rails_helper"

describe Mailer do
  describe "the investment link in customized feasibility emails" do
    let(:investment) { create(:budget_investment, valuator_explanation: "Begründung") }

    def customize(action)
      SiteCustomization::EmailTemplate.create!(
        projekt_phase: investment.budget.projekt_phase,
        mailer_class: "Mailer",
        mailer_action: action,
        locale: I18n.locale,
        subject: "Bürgerbudget",
        body: "<p>Link: {{ investment_url }}</p>"
      )
    end

    %w[budget_investment_feasible budget_investment_unfeasible].each do |action|
      it "fills investment_url in #{action}" do
        customize(action)

        email = Mailer.public_send(action, investment)

        investment_path = "/budgets/#{investment.budget.to_param}/investments/#{investment.to_param}"

        expect(email.body.encoded).to include(investment_path)
      end

      it "lists investment_url as an available variable for #{action}" do
        expect(SiteCustomization::EmailTemplate::EMAIL_TEMPLATES["Mailer##{action}"][:variables])
          .to include("investment_url")
      end
    end
  end

  describe "the selection emails" do
    let(:author) { create(:user, username: "Anna", locale: "de") }
    let(:investment) { create(:budget_investment, author: author, feasibility: "feasible") }

    %w[budget_investment_selected budget_investment_unselected].each do |action|
      it "uses the template customized for the budget phase in #{action}" do
        SiteCustomization::EmailTemplate.create!(
          projekt_phase: investment.budget.projekt_phase,
          mailer_class: "Mailer",
          mailer_action: action,
          locale: "de",
          subject: "Neuigkeiten zu Ihrem Vorschlag",
          body: "<p>Guten Tag {{ username }}</p>"
        )

        email = Mailer.public_send(action, investment)

        expect(email.subject).to eq "Neuigkeiten zu Ihrem Vorschlag"
        expect(email.body.encoded).to include("Guten Tag Anna")
      end

      it "greets in German with the default text in #{action}" do
        email = Mailer.public_send(action, investment)

        expect(email.subject).to eq I18n.t("mailers.#{action}.subject", locale: :de)
        expect(email.body.encoded).to include("Hallo Anna,")
        expect(email.body.encoded).not_to include("Hello")
      end
    end
  end

  describe "the hidden email" do
    let(:author) { create(:user, username: "Anna", locale: "de") }
    let(:proposal) { create(:proposal, author: author, title: "Mehr Bänke im Park") }

    it "uses the customized template" do
      SiteCustomization::EmailTemplate.create!(
        mailer_class: "Mailer",
        mailer_action: "resource_hidden",
        locale: "de",
        subject: "Ihr Beitrag wurde ausgeblendet",
        body: "<p>Guten Tag {{ username }}, {{ resource_text }}</p>"
      )

      email = Mailer.resource_hidden(proposal)

      expect(email.subject).to eq "Ihr Beitrag wurde ausgeblendet"
      expect(email.body.encoded).to include("Guten Tag Anna, Mehr Bänke im Park")
    end

    it "fills the recipient greeting in the customized template" do
      author.update!(first_name: "Anna", last_name: "Muster")
      set_setting("email_templates.recipient_greeting", "full_name")
      SiteCustomization::EmailTemplate.create!(
        mailer_class: "Mailer",
        mailer_action: "resource_hidden",
        locale: "de",
        body: "<p>{{ recipient_greeting }}, {{ username }}</p>"
      )

      email = Mailer.resource_hidden(proposal)

      expect(email.body.encoded).to include("Hallo Anna Muster, Anna")
    end

    it "uses the default text otherwise" do
      email = Mailer.resource_hidden(proposal)

      expect(email.subject).to eq I18n.t("mailers.resource_hidden.subject", locale: :de)
      expect(email.body.encoded).to include("Hallo Anna,")
    end

    it "uses the configured greeting in the default text" do
      author.update!(first_name: "Anna", last_name: "Muster", gender: "female")
      set_setting("email_templates.recipient_greeting", "formal")

      email = Mailer.resource_hidden(proposal)

      expect(email.body.encoded).to include("Sehr geehrte Frau Muster,")
      expect(email.body.encoded).not_to include("Hallo Anna")
    end
  end

  describe "the formular answer created email" do
    let(:author) { create(:user, email: "anna@beispiel.de") }
    let(:formular) { Formular.create!(projekt_phase: create(:projekt_phase)) }

    def answer_with(email)
      field = formular.formular_fields.create!(name: "E-Mail", kind: "email", email_for_confirmation: "1")
      formular.formular_answers.create!(submitter_id: author.id, answers: { field.key => email })
    end

    it "is not sent when the confirmation email goes to the account address" do
      email = Mailer.formular_answer_created(answer_with(" Anna@Beispiel.de "))

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end

    it "is sent when the confirmation email goes to another address" do
      Mailer.formular_answer_created(answer_with("freund@beispiel.de")).deliver_now

      expect(ActionMailer::Base.deliveries.last.to).to eq ["anna@beispiel.de"]
    end
  end

  describe "the individual group users added email" do
    it "links to the group value in /adm" do
      admin = create(:administrator).user
      value = create(:individual_group_value)

      body = Mailer.individual_group_value_users_added(admin.id, value.id).body.decoded

      expect(body).to include "/adm/individual_groups/#{value.individual_group.id}/individual_group_values/#{value.id}"
      expect(body).not_to include "/admin/"
    end
  end

  describe "the new valuator assignment email" do
    it "links to the valuation of the investment in /adm" do
      investment = create(:budget_investment)
      valuator = Valuator.create!(user: create(:user))
      assignment = Budget::ValuatorAssignment.create!(valuator: valuator, investment: investment)

      body = Mailer.new_valuator_assignment(assignment).body.decoded

      expect(body).to include "/adm/valuation/investments/#{investment.id}/edit"
      expect(body).not_to include "/valuation/budgets/"
    end
  end

  describe "the email about several new valuator assignments" do
    let(:valuator) { create(:valuator) }

    it "lists every proposal with a link to its valuation in /adm" do
      investments = create_list(:budget_investment, 2)

      mail = Mailer.new_valuator_assignments(valuator, investments.map(&:id))

      expect(mail.to).to eq [valuator.user.email]
      expect(mail.subject).to include "2"
      investments.each do |investment|
        expect(mail.body.decoded).to include investment.title
        expect(mail.body.decoded).to include "/adm/valuation/investments/#{investment.id}/edit"
      end
    end

    it "sends nothing when the proposals are gone by then" do
      expect { Mailer.new_valuator_assignments(valuator, [0]).deliver_now }
        .not_to change { ActionMailer::Base.deliveries.size }
    end
  end

  describe "#welcome" do
    let(:user) { create(:user, username: "lena84") }

    def customize(subject:, body:)
      SiteCustomization::EmailTemplate.create!(
        projekt_phase: nil, mailer_class: "Mailer", mailer_action: "welcome",
        locale: I18n.default_locale, subject: subject, body: body
      )
    end

    it "uses the administrators' subject and body with the variables filled in" do
      customize(subject: "Willkommen, {{ username }}", body: "<p>{{ recipient_greeting }}, schön dass Sie da sind.</p>")

      email = Mailer.welcome(user)

      expect(email.subject).to eq "Willkommen, lena84"
      expect(email.body.encoded).to include(user.recipient_greeting)
    end

    it "falls back to the default copy while the template is empty" do
      customize(subject: "", body: "")

      email = Mailer.welcome(user)

      expect(email.subject).to eq I18n.t("mailers.welcome.subject", org_name: Setting["org_name"],
                                                                    locale: I18n.default_locale)
      expect(email.body.encoded).to include(I18n.t("mailers.welcome.body", locale: I18n.default_locale))
    end

    it "is written in the language of the user" do
      user.update!(locale: "de")

      email = Mailer.welcome(user)

      expect(email.subject).to eq I18n.t("mailers.welcome.subject", org_name: Setting["org_name"], locale: :de)
    end
  end

  describe "the review result in the emails about a proposal" do
    let(:investment) do
      create(:budget_investment, author: create(:user, locale: "de"), feasibility: "feasible",
                                 valuation_finished: true, valuator_explanation: "<p>Criteria note</p>")
    end

    def text_of(email)
      Capybara.string(email.body.decoded).text(normalize_ws: true)
    end

    %w[feasible feasible_with_changes unfeasible selected unselected].each do |result|
      action = "budget_investment_#{result}"

      it "stands below its own heading next to the criteria note in #{action}" do
        investment.update!(review_result: "<p>Built in spring</p>")

        text = text_of(Mailer.public_send(action, investment))
        note_key = "shared.criteria_explanation"
        note_key = "budget_investment_unfeasible.reason" if result == "unfeasible"
        note_heading = I18n.t("mailers.#{note_key}", locale: :de)

        expect(text).to include("#{note_heading} Criteria note")
        expect(text).to include("#{I18n.t("mailers.shared.review_result", locale: :de)} Built in spring")
      end

      it "adds nothing to #{action} without a review result" do
        text = text_of(Mailer.public_send(action, investment))

        expect(text).not_to include(I18n.t("mailers.shared.review_result", locale: :de))
        expect(text).not_to include(I18n.t("mailers.shared.criteria_explanation", locale: :de))
      end

      it "fills review_result in a customized #{action}" do
        investment.update!(review_result: "<p>Built in spring</p>")
        SiteCustomization::EmailTemplate.create!(
          projekt_phase: investment.budget.projekt_phase, mailer_class: "Mailer", mailer_action: action,
          locale: "de", subject: "Bürgerbudget", body: "<p>Ergebnis: {{ review_result }}</p>"
        )

        expect(text_of(Mailer.public_send(action, investment))).to include("Ergebnis: Built in spring")
      end
    end

    %w[selected unselected].each do |result|
      action = "budget_investment_#{result}"

      context "in #{action} while the criteria check is not finished" do
        before { investment.update!(valuation_finished: false, review_result: "<p>Built in spring</p>") }

        it "keeps the criteria note out and still shows the review result" do
          text = text_of(Mailer.public_send(action, investment))

          expect(text).not_to include("Criteria note")
          expect(text).not_to include(I18n.t("mailers.shared.criteria_explanation", locale: :de))
          expect(text).to include("#{I18n.t("mailers.shared.review_result", locale: :de)} Built in spring")
        end

        it "leaves feasibility_explanation empty in a customized email until the check is finished" do
          SiteCustomization::EmailTemplate.create!(
            projekt_phase: investment.budget.projekt_phase, mailer_class: "Mailer", mailer_action: action,
            locale: "de", subject: "Bürgerbudget",
            body: "<p>Hinweis: [{{ feasibility_explanation }}] Ergebnis: {{ review_result }}</p>"
          )

          expect(text_of(Mailer.public_send(action, investment)))
            .to include("Hinweis: [] Ergebnis: Built in spring")

          investment.update!(valuation_finished: true)

          expect(text_of(Mailer.public_send(action, investment))).to include("Hinweis: [Criteria note]")
        end
      end
    end
  end
end

require "rails_helper"

describe Mailer do
  def html_of(email)
    (email.html_part || email).body.decoded.dup.force_encoding(Encoding::UTF_8)
  end

  def register(event, email, confirmed: true)
    registration = event.projekt_event_registrations.new(first_name: "Anna", last_name: "Beispiel", email: email)
    registration.skip_email_confirmation! if confirmed
    registration.save!
    registration
  end

  # pins today's behaviour: without an address the after_action calls `mail` for an action that has no
  # template of its own, so Rails may raise a missing template error. Either way nothing is delivered.
  def deliver_ignoring_missing_template(mail)
    mail.deliver_now
  rescue ActionView::MissingTemplate
    nil
  end

  describe "#projekt_event_registration_confirmation_email" do
    let(:event) { create(:projekt_event, title: "Stadtlabor", registration_enabled: true) }
    let(:registration) { register(event, "anna@beispiel.de", confirmed: false) }
    let(:email) { Mailer.projekt_event_registration_confirmation_email(registration) }

    it "goes to the address of the registration" do
      expect(email.to).to eq ["anna@beispiel.de"]
    end

    it "uses the title of the event as subject" do
      expect(email.subject).to eq "Stadtlabor"
    end

    it "greets the registrant by name and contains the confirmation link" do
      body = html_of(email)

      expect(body).to include("Anna Beispiel")
      expect(body).to include("/projekt_event_registrations/confirm/#{registration.confirmation_token}")
    end

    it "is not delivered without an address" do
      allow(registration).to receive(:email).and_return("")

      expect { deliver_ignoring_missing_template(email) }.not_to change { ActionMailer::Base.deliveries.count }
    end

    it "is not delivered to an @example.com address" do
      registration.update_columns(email: "anna@example.com")

      expect { email.deliver_now }.not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#projekt_event_registration_email" do
    let(:event) do
      create(:projekt_event, title: "Stadtlabor", registration_enabled: true, max_attendees: 1,
                             confirmation_email_text: "Sie sind dabei.",
                             waitlist_email_text: "Sie stehen auf der Warteliste.")
    end

    it "sends the confirmation text to a confirmed registration" do
      registration = register(event, "anna@beispiel.de")

      email = Mailer.projekt_event_registration_email(registration)

      expect(email.to).to eq ["anna@beispiel.de"]
      expect(email.subject).to eq "Stadtlabor"
      expect(html_of(email)).to include("Sie sind dabei.")
      expect(html_of(email)).to include("Stadtlabor")
    end

    it "gives a confirmed registration the calendar file of the event, a waitlisted none" do
      confirmed = register(event, "first@beispiel.de")
      waitlisted = register(event, "second@beispiel.de")

      expect(html_of(Mailer.projekt_event_registration_email(confirmed))).to include("/events/#{event.id}.ics")
      expect(html_of(Mailer.projekt_event_registration_email(waitlisted))).not_to include(".ics")
    end

    it "sends the waitlist text to a registration beyond the attendee limit" do
      register(event, "first@beispiel.de")
      registration = register(event, "second@beispiel.de")

      email = Mailer.projekt_event_registration_email(registration)

      expect(registration.status).to eq "waitlisted"
      expect(html_of(email)).to include("Sie stehen auf der Warteliste.")
      expect(html_of(email)).not_to include("Sie sind dabei.")
    end

    it "sends the waitlist text to every status other than confirmed" do
      registration = register(event, "anna@beispiel.de", confirmed: false)

      email = Mailer.projekt_event_registration_email(registration)

      expect(registration.status).to eq "pending_confirmation"
      expect(html_of(email)).to include("Sie stehen auf der Warteliste.")
    end

    it "keeps links and line breaks of the text but removes other markup" do
      text = 'Infos <a href="https://beispiel.de/info">hier</a><br><b>fett</b><script>x()</script>'
      event.update!(confirmation_email_text: text)
      registration = register(event, "anna@beispiel.de")

      body = html_of(Mailer.projekt_event_registration_email(registration))

      expect(body).to include('href="https://beispiel.de/info"')
      expect(body).not_to include("<b>")
      expect(body).not_to include("<script")
    end

    it "is not delivered when the confirmation text is blank" do
      event.update!(confirmation_email_text: "")
      registration = register(event, "anna@beispiel.de")

      expect { Mailer.projekt_event_registration_email(registration).deliver_now }
        .not_to change { ActionMailer::Base.deliveries.count }
    end

    it "is not delivered when the waitlist text is blank" do
      event.update!(waitlist_email_text: nil)
      register(event, "first@beispiel.de")
      registration = register(event, "second@beispiel.de")

      expect { Mailer.projekt_event_registration_email(registration).deliver_now }
        .not_to change { ActionMailer::Base.deliveries.count }
    end

    it "is not delivered without an address" do
      registration = register(event, "anna@beispiel.de")
      allow(registration).to receive(:email).and_return("")

      expect { deliver_ignoring_missing_template(Mailer.projekt_event_registration_email(registration)) }
        .not_to change { ActionMailer::Base.deliveries.count }
    end

    it "is not delivered to an @example.com address" do
      registration = register(event, "anna@example.com")

      expect { Mailer.projekt_event_registration_email(registration).deliver_now }
        .not_to change { ActionMailer::Base.deliveries.count }
    end
  end

  describe "#formular_follow_up_letter" do
    let(:formular) { Formular.create!(projekt_phase: create(:projekt_phase)) }
    let(:field) { formular.formular_fields.create!(name: "E-Mail", kind: "email", email_for_confirmation: "1") }
    let(:answer) { formular.formular_answers.create!(answers: { field.key => "lena@beispiel.de" }) }
    let(:show_button) { true }
    let(:letter) do
      FormularFollowUpLetter.create!(formular: formular, subject: "Rueckfrage zu Ihrer Eingabe",
                                     from: "beteiligung@beispiel.de", body: "<p>Guten Tag Frau Muster</p>",
                                     show_follow_up_button: show_button)
    end
    let(:recipient) { letter.recipients.create!(formular_answer: answer, email: "lena@beispiel.de") }
    let(:email) { Mailer.formular_follow_up_letter(letter, recipient) }

    it "goes to the address of the recipient" do
      expect(email.to).to eq ["lena@beispiel.de"]
    end

    it "uses the subject of the letter" do
      expect(email.subject).to eq "Rueckfrage zu Ihrer Eingabe"
    end

    it "shows the text of the letter" do
      expect(html_of(email)).to include("Guten Tag Frau Muster")
    end

    it "adds a button to the form with the token of the recipient when the letter asks for it" do
      body = html_of(email)

      expect(body).to include(I18n.t("mailers.formular_follow_up_letter.button_text"))
      expect(body).to include("token=#{recipient.subscription_token}")
    end

    context "when the letter has no follow-up button" do
      let(:show_button) { false }

      it "leaves the button out" do
        expect(html_of(email)).not_to include(I18n.t("mailers.formular_follow_up_letter.button_text"))
      end
    end

    it "is not delivered to an @example.com address" do
      address = Struct.new(:email, :subscription_token).new("lena@example.com", "token")

      expect { Mailer.formular_follow_up_letter(letter, address).deliver_now }
        .not_to change { ActionMailer::Base.deliveries.count }
    end
  end
end

require "rails_helper"

# The emails a citizen gets when they register for an event on the portal: the request to confirm
# their address (projekt_event_registration_confirmation_email) and the registration notice with the
# event's text (projekt_event_registration_email).
describe "Emails about an event registration", type: :request do
  include ActiveJob::TestHelper

  let(:event) do
    create(:projekt_event, registration_enabled: true, max_attendees: 1,
                           confirmation_email_text: "See you there",
                           waitlist_email_text: "You are on the list")
  end

  def register(email: "anna@consul.dev", projekt_event: event)
    post projekt_event_projekt_event_registrations_path(projekt_event), params: {
      projekt_event_registration: { first_name: "Anna", last_name: "Example", email: email }
    }
  end

  def registration
    ProjektEventRegistration.last
  end

  describe "a visitor registers with an address" do
    it "mails a link to confirm the address and nothing else yet" do
      expect { register }
        .to have_enqueued_mail(Mailer, :projekt_event_registration_confirmation_email).with(having_attributes(
          email: "anna@consul.dev"
        ))
        .and(have_enqueued_mail(Mailer, :projekt_event_registration_email).exactly(0).times)

      expect(registration.status).to eq "pending_confirmation"
    end

    it "sends the registration notice once the link is followed" do
      register

      expect { get confirm_projekt_event_registration_path(token: registration.confirmation_token) }
        .to have_enqueued_mail(Mailer, :projekt_event_registration_email).with(registration)

      expect(registration.reload.status).to eq "confirmed"
      perform_enqueued_jobs
      expect(ActionMailer::Base.deliveries.last.body.encoded).to include "See you there"
    end

    it "does not send the registration notice again when the link is followed a second time" do
      register
      get confirm_projekt_event_registration_path(token: registration.confirmation_token)

      expect { get confirm_projekt_event_registration_path(token: registration.confirmation_token) }
        .not_to have_enqueued_mail(Mailer, :projekt_event_registration_email)

      expect(flash[:notice]).to eq I18n.t("custom.projekt_events.registration.already_confirmed")
    end

    it "sends the waiting list text when the event is full by the time the link is followed" do
      register(email: "first@consul.dev")
      get confirm_projekt_event_registration_path(token: registration.confirmation_token)
      register(email: "second@consul.dev")
      second = registration

      perform_enqueued_jobs do
        get confirm_projekt_event_registration_path(token: second.confirmation_token)
      end

      expect(second.reload.status).to eq "waitlisted"
      expect(ActionMailer::Base.deliveries.last.to).to eq ["second@consul.dev"]
      expect(ActionMailer::Base.deliveries.last.body.encoded).to include "You are on the list"
    end

    it "sends nothing when the address is malformed" do
      expect { register(email: "no-address") }
        .not_to have_enqueued_mail(Mailer, :projekt_event_registration_confirmation_email)

      expect(ProjektEventRegistration.count).to eq 0
      expect(response).to have_http_status(:redirect)
    end

    # pins today's behaviour: the portal does not check whether registration is switched on for the event
    it "still registers and mails when registration is switched off for the event" do
      event.update!(registration_enabled: false)

      expect { register }.to have_enqueued_mail(Mailer, :projekt_event_registration_confirmation_email)

      expect(registration.projekt_event).to eq event
    end
  end

  describe "a signed-in citizen registers with the address of their account" do
    before { login_as(create(:user, email: "anna@consul.dev")) }

    it "sends the registration notice right away and no confirmation link" do
      expect { register(email: "ANNA@consul.dev") }
        .to have_enqueued_mail(Mailer, :projekt_event_registration_email).with(having_attributes(
          email: "ANNA@consul.dev"
        ))
        .and(have_enqueued_mail(Mailer, :projekt_event_registration_confirmation_email).exactly(0).times)

      expect(registration.status).to eq "confirmed"
    end

    it "queues the notice but delivers nothing when the event has no text for it" do
      event.update!(confirmation_email_text: "")

      expect { register }.to have_enqueued_mail(Mailer, :projekt_event_registration_email)
      perform_enqueued_jobs

      expect(registration.status).to eq "confirmed"
      expect(ActionMailer::Base.deliveries).to be_empty
    end

    it "mails the next person on the waiting list when the citizen cancels a confirmed registration" do
      register
      own = registration
      waiting = event.projekt_event_registrations.new(first_name: "Bo", last_name: "Example",
                                                      email: "bo@consul.dev")
      waiting.skip_email_confirmation!
      waiting.save!

      expect { delete projekt_event_projekt_event_registration_path(event, own) }
        .to have_enqueued_mail(Mailer, :projekt_event_registration_email).with(waiting)

      expect(ProjektEventRegistration.exists?(own.id)).to be false
      expect(waiting.reload.status).to eq "confirmed"
    end

    it "mails nobody when the cancelled registration was only on the waiting list" do
      other = event.projekt_event_registrations.new(first_name: "Bo", last_name: "Example",
                                                    email: "bo@consul.dev")
      other.skip_email_confirmation!
      other.save!
      register
      own = registration

      expect { delete projekt_event_projekt_event_registration_path(event, own) }
        .not_to have_enqueued_mail(Mailer, :projekt_event_registration_email)

      expect(own.status).to eq "waitlisted"
      expect(ProjektEventRegistration.exists?(own.id)).to be false
    end
  end

  describe "someone registers with an address the event lists for its organisers" do
    it "sends the registration notice right away and no confirmation link" do
      allow_any_instance_of(ProjektEvent).to receive(:admin_emails_include?).and_return(true)

      expect { register(email: "organiser@consul.dev") }
        .to have_enqueued_mail(Mailer, :projekt_event_registration_email)
        .and(have_enqueued_mail(Mailer, :projekt_event_registration_confirmation_email).exactly(0).times)

      expect(registration.status).to eq "confirmed"
    end
  end
end

require "rails_helper"

describe "Projekt event registrations", type: :request do
  let(:projekt_event) { create(:projekt_event, registration_enabled: true, max_attendees: 10) }

  # xhr: true sends the form as the page does with scripts.
  def register(extra = {})
    extra = extra.dup
    xhr = extra.delete(:xhr) || false
    post projekt_event_projekt_event_registrations_path(projekt_event),
         params: {
           projekt_event_registration: {
             first_name: "Anna", last_name: "Beispiel", email: "anna@example.org"
           }.merge(extra)
         },
         xhr: xhr
  end

  def text(name, **options)
    ERB::Util.html_escape(I18n.t("custom.projekt_events.registration.#{name}", **options))
  end

  %w[a..b@gmail.com .ab@gmail.com ab.@gmail.com].each do |malformed|
    it "refuses #{malformed} without a registration or a mail" do
      expect { register(email: malformed) }.not_to have_enqueued_mail

      expect(ProjektEventRegistration.count).to eq 0
    end
  end

  it "keeps an existing registration with such an address editable" do
    register
    registration = ProjektEventRegistration.sole
    registration.update_column(:email, "a..b@gmail.com")

    expect(registration.reload.update(first_name: "Anne")).to be true
  end

  it "creates a registration for an ordinary submission" do
    expect { register }.to change { ProjektEventRegistration.count }.by(1)
  end

  it "silently drops a submission that fills the honeypot" do
    expect { register(subtitle: "http://spam.example") }
      .not_to change { ProjektEventRegistration.count }

    expect(response).to have_http_status(:ok)
  end

  it "sends no mail when the honeypot is filled" do
    expect { register(subtitle: "bot") }
      .not_to change { ActiveJob::Base.queue_adapter.enqueued_jobs.count }
  end

  it "does not reject a submission made quickly, since the timestamp check is off" do
    expect { register }.to change { ProjektEventRegistration.count }.by(1)

    expect(flash[:error]).to be_blank
  end

  it "keeps accepting a second registration in the same session" do
    register
    other_event = create(:projekt_event, registration_enabled: true, max_attendees: 10)

    expect {
      post projekt_event_projekt_event_registrations_path(other_event),
           params: { projekt_event_registration: {
             first_name: "Bo", last_name: "Beispiel", email: "bo@example.org"
           } }
    }.to change { ProjektEventRegistration.count }.by(1)
  end

  context "registration without an attendee limit" do
    let(:projekt_event) { create(:projekt_event, registration_enabled: true, max_attendees: nil) }

    it "confirms the registrant and shows the form without capacity" do
      login_as(create(:user, email: "anna@example.org"))

      post projekt_event_projekt_event_registrations_path(projekt_event),
           params: {
             projekt_event_registration: {
               first_name: "Anna", last_name: "Beispiel", email: "anna@example.org"
             }
           },
           xhr: true

      expect(projekt_event.projekt_event_registrations.last.status).to eq "confirmed"
      expect(response.body).to include "projekt-event-registration-#{projekt_event.id}"
      expect(response.body).to include "dt-event-registration--form"
      expect(response.body).to include text("confirmed")
      expect(response.body).to include "Anna Beispiel"
      expect(response.body).not_to include "dt-detail-form--subline"
    end
  end

  context "registration with an attendee limit" do
    it "shows the remaining places and asks a guest to confirm the address" do
      register(xhr: true)

      expect(response.body).to include text("spots_available", available: 10, total: 10)
      expect(response.body).to include text("confirmation_email_sent")
      expect(response.body).to include "dt-event-registration--form"
    end

    it "says what went wrong in the block of the registration" do
      register(xhr: true)
      register(xhr: true)

      expect(ProjektEventRegistration.count).to eq 1
      expect(response.body).to include "callout alert"
    end
  end

  context "without scripts" do
    it "comes back to the page of the event with what happened" do
      register

      expect(response).to redirect_to projekt_event_path(projekt_event)
      expect(flash[:notice]).to eq text("confirmation_email_sent")
    end
  end

  describe "cancelling" do
    it "takes the registration of the visitor away and says so" do
      user = create(:user, email: "anna@example.org")
      login_as(user)
      register(xhr: true)
      registration = ProjektEventRegistration.sole

      delete projekt_event_projekt_event_registration_path(projekt_event, registration), xhr: true

      expect(ProjektEventRegistration.count).to eq 0
      expect(response.body).to include text("cancelled")
    end

    it "leaves the registration of somebody else alone" do
      register
      registration = ProjektEventRegistration.sole
      login_as(create(:user))

      delete projekt_event_projekt_event_registration_path(projekt_event, registration), xhr: true

      expect(ProjektEventRegistration.count).to eq 1
      expect(response.body).to include text("error")
    end
  end

  describe "the link of the confirmation mail" do
    it "confirms the registration and leads to the page of the event" do
      register
      registration = ProjektEventRegistration.sole

      get confirm_projekt_event_registration_path(token: registration.confirmation_token)

      expect(registration.reload.status).to eq "confirmed"
      expect(response).to redirect_to projekt_event_path(projekt_event)
      expect(flash[:notice]).to eq text("confirmed")
    end
  end
end

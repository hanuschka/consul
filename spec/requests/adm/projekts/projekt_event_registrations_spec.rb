require "rails_helper"

describe "Adm event registrations", type: :request do
  include ActiveJob::TestHelper

  let(:phase) { create(:projekt_phase, type: "ProjektPhase::EventPhase") }
  let(:projekt) { phase.projekt }
  let(:event) { create(:projekt_event, projekt_phase: phase, registration_enabled: true, max_attendees: 1) }
  let(:actor) { create(:administrator).user }
  let(:registrations_path) { adm_projekts_phase_projekt_event_registrations_path(phase, event) }

  before { login_as(actor) }

  def register(email, confirmed: true)
    registration = event.projekt_event_registrations.new(first_name: "Anna", last_name: "Beispiel", email: email)
    registration.skip_email_confirmation! if confirmed
    registration.save!
    registration
  end

  def destroy_registration(registration)
    delete adm_projekts_phase_projekt_event_registration_path(phase, event, registration)
  end

  def resend_confirmation(registration)
    post resend_confirmation_adm_projekts_phase_projekt_event_registration_path(phase, event, registration)
  end

  def manager_user(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  describe "deleting a registration" do
    let!(:confirmed) { register("confirmed@example.org") }

    it "removes the registration" do
      expect { destroy_registration(confirmed) }.to change(ProjektEventRegistration, :count).by(-1)

      expect(response).to redirect_to registrations_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_event_registrations.destroy.success")
    end

    it "confirms the oldest waitlisted registration and mails only that person" do
      later = register("later@example.org")
      earlier = register("earlier@example.org")
      later.update_column(:created_at, 1.hour.ago)
      earlier.update_column(:created_at, 2.hours.ago)

      expect { destroy_registration(confirmed) }
        .to have_enqueued_mail(Mailer, :projekt_event_registration_email).with(earlier).exactly(:once)
        .and have_enqueued_mail(Mailer, :projekt_event_registration_email).exactly(:once)

      expect(earlier.reload.status).to eq "confirmed"
      expect(later.reload.status).to eq "waitlisted"
    end

    it "mails nobody when a waitlisted registration is removed" do
      waitlisted = register("waitlisted@example.org")

      expect { destroy_registration(waitlisted) }.not_to have_enqueued_mail

      expect(confirmed.reload.status).to eq "confirmed"
    end
  end

  describe "resending the confirmation" do
    it "mails a registration that is still pending" do
      pending_registration = register("pending@example.org", confirmed: false)

      expect { resend_confirmation(pending_registration) }
        .to have_enqueued_mail(Mailer, :projekt_event_registration_confirmation_email).with(pending_registration)

      expect(response).to redirect_to registrations_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_event_registrations.resend_confirmation.success")
    end

    it "mails nothing for a confirmed registration and says why" do
      confirmed = register("confirmed@example.org")

      expect { resend_confirmation(confirmed) }.not_to have_enqueued_mail

      expect(response).to redirect_to registrations_path
      expect(flash[:alert]).to eq I18n.t("adm.projekts.projekt_event_registrations.resend_confirmation.not_pending")
    end
  end

  describe "access" do
    let!(:registration) { register("confirmed@example.org") }

    context "as a projekt manager with manage on the projekt" do
      let(:actor) { manager_user(:manage) }

      it "may delete a registration" do
        expect { destroy_registration(registration) }.to change(ProjektEventRegistration, :count).by(-1)
      end
    end

    context "as a projekt manager with another permission only" do
      let(:actor) { manager_user(:moderate) }

      it "is redirected" do
        expect { destroy_registration(registration) }.not_to change(ProjektEventRegistration, :count)

        expect(response).to redirect_to root_path
      end
    end

    context "as a plain user" do
      let(:actor) { create(:user) }

      it "is redirected" do
        expect { destroy_registration(registration) }.not_to change(ProjektEventRegistration, :count)

        expect(response).to redirect_to root_path
      end
    end
  end
end

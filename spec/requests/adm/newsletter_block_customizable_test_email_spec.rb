require "rails_helper"

describe "Test email of an email template in /adm", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:template) do
    SiteCustomization::EmailTemplate.create!(
      mailer_class: "Mailer", mailer_action: "budget_investment_selected", locale: "de",
      subject: "Ausgewählt: {{ investment_title }}", body: "<p>Hallo {{ recipient_greeting }}</p>"
    )
  end

  def send_test
    post send_test_adm_email_template_path(template)
  end

  it "mails the stored text with placeholders to the administrator who pressed the button" do
    login_as(admin)

    expect { send_test }
      .to have_enqueued_mail(Mailer, :customizable_test_email)
      .with(admin.email, "Ausgewählt: [investment_title]", a_string_including("Hallo [recipient_greeting]"))
      .once

    expect(response.media_type).to eq "text/vnd.turbo-stream.html"
  end

  # pins today's behaviour: a template without own text still sends a test email
  it "sends a test email for a template without own text, with the template key as subject" do
    template.update!(subject: "", body: "")
    login_as(admin)

    expect { send_test }
      .to have_enqueued_mail(Mailer, :customizable_test_email)
      .with(admin.email, "Mailer#budget_investment_selected", "")
  end

  it "mails a projekt manager who may manage the projekt of a phase template" do
    phase = create(:proposal_phase)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, projekt: phase.projekt, projekt_manager: manager,
                                        permissions: ["manage"])
    template.update!(projekt_phase: phase)
    login_as(manager.user)

    expect { send_test }
      .to have_enqueued_mail(Mailer, :customizable_test_email)
      .with(manager.user.email, "Ausgewählt: [investment_title]", anything)
  end

  it "does not mail a projekt manager for a global template" do
    login_as(create(:projekt_manager, :manage_all).user)

    expect { send_test }.not_to have_enqueued_mail(Mailer, :customizable_test_email)

    expect(response).to redirect_to(root_path)
    expect(flash[:alert]).to eq I18n.t("adm.not_authorized")
  end

  it "does not mail a citizen" do
    login_as(create(:user))

    expect { send_test }.not_to have_enqueued_mail(Mailer, :customizable_test_email)

    expect(response).to redirect_to(root_path)
    expect(flash[:alert]).to eq I18n.t("adm.not_authorized")
  end
end

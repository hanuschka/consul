require "rails_helper"

describe "Invitation emails for a role in /adm", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def invite(email, role: "moderator")
    post create_pending_adm_role_assignment_path, params: { role: role, email: email }
  end

  def invitation_for(email)
    PendingRoleAssignment.find_by(email: email)
  end

  it "mails the invited address the link to register" do
    login_as(admin)

    expect { invite("neue.kollegin@example.org") }.to have_enqueued_mail(Mailer, :pending_role_invite).once

    invitation = invitation_for("neue.kollegin@example.org")
    expect(invitation.role_type).to eq "Moderator"
    expect(invitation.created_by).to eq admin
  end

  it "mails the invitation for the record that was stored" do
    login_as(admin)

    expect { invite("neue.kollegin@example.org", role: "projekt_manager") }
      .to have_enqueued_mail(Mailer, :pending_role_invite)
      .with(having_attributes(email: "neue.kollegin@example.org", role_type: "ProjektManager"))
  end

  it "lets offer managers invite further offer managers" do
    login_as(create(:user).tap { |user| OfferManager.create!(user: user) })

    expect { invite("anbieter@example.org", role: "offer_manager") }
      .to have_enqueued_mail(Mailer, :pending_role_invite)

    expect(invitation_for("anbieter@example.org").role_type).to eq "OfferManager"
  end

  # pins today's behaviour: nothing checks whether the address already has an account
  it "also mails an address that already has an account" do
    create(:user, email: "schon.da@example.org")
    login_as(admin)

    expect { invite("schon.da@example.org") }.to have_enqueued_mail(Mailer, :pending_role_invite)

    expect(invitation_for("schon.da@example.org")).to be_present
  end

  it "sends nothing for an address that is not valid" do
    login_as(admin)

    expect { invite("kein-email") }.not_to have_enqueued_mail(Mailer, :pending_role_invite)

    expect(PendingRoleAssignment.count).to eq 0
    expect(flash[:alert]).to be_present
  end

  it "sends nothing when the address was already invited for this role" do
    login_as(admin)
    invite("neue.kollegin@example.org")

    expect { invite("neue.kollegin@example.org") }.not_to have_enqueued_mail(Mailer, :pending_role_invite)

    expect(PendingRoleAssignment.count).to eq 1
  end

  it "sends nothing when somebody without the permission tries to invite" do
    login_as(create(:user))

    expect { invite("neue.kollegin@example.org") }.not_to have_enqueued_mail(Mailer, :pending_role_invite)

    expect(PendingRoleAssignment.count).to eq 0
  end
end

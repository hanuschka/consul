require "rails_helper"

describe "Adm officing: adding an offline voter while the register cannot be reached", type: :request do
  let(:budget) { create(:budget, :with_heading) }
  let(:officer) { create(:administrator).user }
  let(:voter) do
    { first_name: "Erika", last_name: "Muster", gender: "female", date_of_birth: "1980-05-01",
      city_name: "Siegburg", plz: "53721", street_name: "Hauptstraße", street_number: "5" }
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)

    officing_manager = OfficingManager.create!(user: officer)
    OfficingManagerAssignment.create!(officing_manager: officing_manager, projekt_phase: budget.projekt_phase)
    budget.phases.where.not(kind: "balloting").update_all(enabled: false)
    budget.phases.where(kind: "balloting")
          .update_all(enabled: true, starts_at: 1.week.ago, ends_at: 1.week.from_now)

    login_as(officer)

    set_setting("feature.melderegister", "active")
    allow_any_instance_of(RemoteCensusApi).to receive(:call).and_raise(RemoteCensusApi::Unavailable)
  end

  def add_voter(**options)
    post do_verify_user_adm_officing_budget_path(budget),
         params: { user: voter, form_registered_address_city_id: "0", **options }
  end

  it "shows the form again with a message and stores nobody" do
    expect { add_voter }.not_to change { User.with_hidden.count }

    expect(response).to have_http_status(:unprocessable_entity)
    message = I18n.t("adm.officing.verification.errors.register_unavailable")
    expect(CGI.unescapeHTML(response.body)).to include message
    expect(response.body).to include "Hauptstraße"
  end

  it "adds the voter when the officer marks them as verified" do
    expect { add_voter(mark_as_verified: "1") }.to change { User.with_hidden.count }.by(1)

    expect(User.with_hidden.order(:id).last.verified_at).to be_present
  end
end

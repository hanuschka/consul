require "rails_helper"

describe "Adm poll go-live confirmation", type: :request do
  let(:admin) { create(:administrator).user }
  let(:projekt_phase) { create(:projekt_phase, :voting_phase) }
  let!(:poll) { create(:poll, projekt_phase: projekt_phase, live: false) }
  let(:scope) { "adm.projekts.phases.poll_questions.test_mode" }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)

    Poll::Voter.create!(poll: poll, user: create(:user), origin: "web")

    login_as(admin)
  end

  def confirm_text(key, **options)
    ERB::Util.html_escape(I18n.t("#{scope}.#{key}", **options))
  end

  it "tells the admin how many booth ballots releasing the poll deletes" do
    2.times { Poll::Voter.create!(poll: poll, user: create(:user), origin: "booth") }

    get poll_questions_adm_projekts_phase_path(projekt_phase)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(confirm_text(:go_live_confirm_with_booth_votes, count: 2))
  end

  it "keeps the general warning while no booth ballot was recorded" do
    get poll_questions_adm_projekts_phase_path(projekt_phase)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(confirm_text(:go_live_confirm))
  end
end

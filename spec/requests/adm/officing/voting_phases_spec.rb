require "rails_helper"

describe "Adm officing voting phases in test mode", type: :request do
  let(:voting_phase) { create(:projekt_phase, :voting_phase) }
  let!(:poll) { create(:poll, projekt_phase: voting_phase, live: false) }
  let(:officer) { create(:administrator).user }
  let(:officing_manager) { OfficingManager.create!(user: officer) }
  let(:notice_title) { I18n.t("adm.officing.voting_phases.test_mode.notice_title") }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)

    allow_any_instance_of(ProjektPhase::VotingPhase).to receive(:permission_problem).and_return(nil)

    OfficingManagerAssignment.create!(officing_manager: officing_manager, projekt_phase: voting_phase)

    login_as(officer)
  end

  describe "recording desk" do
    let(:offline_user) { create(:user) }

    def open_desk
      get officing_desk_adm_officing_voting_phase_path(voting_phase, offline_user_id: offline_user.id)
    end

    it "warns that votes recorded in test mode are deleted on release" do
      open_desk

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(notice_title)
    end

    it "shows no notice once the poll is live" do
      poll.go_live!

      open_desk

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include(notice_title)
    end
  end

  it "warns on the voter-entry step while the poll is in test mode" do
    get verify_user_adm_officing_voting_phase_path(voting_phase)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include(notice_title)
  end

  it "marks only the poll in test mode in the home table and the menu" do
    badge_label = I18n.t("adm.officing.voting_phases.test_mode.badge")
    live_voting_phase = create(:projekt_phase, :voting_phase)
    create(:poll, projekt_phase: live_voting_phase, live: true)
    OfficingManagerAssignment.create!(officing_manager: officing_manager, projekt_phase: live_voting_phase)

    get adm_officing_root_path

    page = Capybara.string(response.body)
    menu = page.find("nav.adm-menu")

    expect(page.find("tr", text: voting_phase.projekt.name)).to have_text(badge_label)
    expect(page.find("tr", text: live_voting_phase.projekt.name)).not_to have_text(badge_label)
    expect(menu.find("a", text: voting_phase.projekt.name)).to have_text(badge_label)
    expect(menu.find("a", text: live_voting_phase.projekt.name)).not_to have_text(badge_label)
  end
end

require "rails_helper"

describe "Adm proposal cover video", type: :request do
  include ActiveJob::TestHelper

  let(:projekt_phase) { create(:proposal_phase) }
  let(:projekt) { projekt_phase.projekt }
  let!(:proposal) { create(:proposal, projekt_phase: projekt_phase) }
  let(:remove_path) { cover_video_adm_projekts_phase_proposal_path(projekt_phase, proposal) }

  let!(:cover_video) do
    CoverVideo.create!(
      cover_videoable: proposal,
      user: proposal.author,
      attachment: Rack::Test::UploadedFile.new(file_fixture("cover_video.mp4"), "video/mp4")
    )
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def sign_in_with(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    login_as(manager.user)
  end

  it "lets an admin remove the video" do
    login_as(create(:administrator).user)

    delete remove_path

    expect(response).to redirect_to(adm_projekts_phase_proposal_path(projekt_phase, proposal))
    expect(proposal.reload.cover_video).to be nil
  end

  it "lets a projekt manager who moderates remove the video" do
    sign_in_with(:moderate)

    delete remove_path

    expect(proposal.reload.cover_video).to be nil
  end

  it "lets a projekt manager who manages remove the video" do
    sign_in_with(:manage)

    delete remove_path

    expect(proposal.reload.cover_video).to be nil
  end

  it "keeps the video for a projekt manager who only approves" do
    sign_in_with(:approve)

    delete remove_path

    expect(proposal.reload.cover_video).to eq cover_video
  end

  it "keeps the video for a citizen" do
    login_as(create(:user))

    delete remove_path

    expect(proposal.reload.cover_video).to eq cover_video
  end

  describe "on the proposal page" do
    let(:show_path) { adm_projekts_phase_proposal_path(projekt_phase, proposal) }

    it "shows the converted video with a remove button" do
      cover_video.update_columns(status: "ready")
      login_as(create(:administrator).user)

      get show_path

      expect(response.body).to include("<video")
      expect(response.body).to include(remove_path)
    end

    it "says when the conversion failed" do
      cover_video.update_columns(status: "failed")
      login_as(create(:administrator).user)

      get show_path

      expect(response.body).to include(I18n.t("adm.projekts.proposals.show.cover_video_failed"))
      expect(response.body).not_to include("<video")
    end

    it "shows no remove button to a projekt manager who only approves" do
      sign_in_with(:approve)

      get show_path

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include(remove_path)
    end
  end
end

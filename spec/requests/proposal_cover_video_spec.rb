require "rails_helper"

describe "Proposal cover video", type: :request do
  let(:user) { create(:user) }

  let(:projekt_phase) do
    create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
      phase.projekt.update!(activated: true)
      phase.settings.find_by!(key: "feature.form.allow_cover_video").update!(value: "active")
    end
  end

  let(:proposal_params) do
    {
      proposal: {
        projekt_phase_id: projekt_phase.id,
        resource_terms: "1",
        translations_attributes: {
          "0" => {
            locale: I18n.default_locale,
            title: "Mehr Bänke im Stadtpark",
            description: "Damit man sich auf dem Weg ausruhen kann."
          }
        }
      }
    }
  end

  before do
    InvisibleCaptcha.timestamp_enabled = false
    login_as(user)
  end

  after { InvisibleCaptcha.timestamp_enabled = true }

  def upload(fixture, content_type, relation: "cover_video")
    post direct_uploads_path,
         params: {
           direct_upload: { resource_type: "Proposal", resource_relation: relation },
           attachment: Rack::Test::UploadedFile.new(file_fixture(fixture), content_type)
         }
  end

  it "uploads a video ahead of the form" do
    upload("cover_video.mp4", "video/mp4")

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include("filename" => "cover_video.mp4")
    expect(response.parsed_body["cached_attachment"]).to be_present
  end

  it "refuses a file that is not a video" do
    upload("clippy.pdf", "application/pdf")

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body["errors"]).to include "Video has the wrong format. Allowed are MP4, MOV, WebM, M4V."
  end

  it "saves the uploaded video with the proposal and starts converting it" do
    upload("cover_video.mp4", "video/mp4")
    cached_attachment = response.parsed_body["cached_attachment"]

    params = proposal_params.deep_merge(
      proposal: { cover_video_attributes: { user_id: user.id, cached_attachment: cached_attachment } }
    )

    expect { post proposals_path, params: params }.to have_enqueued_job(CoverVideos::ProcessJob)

    cover_video = Proposal.last.cover_video
    expect(cover_video.attachment.filename.to_s).to eq "cover_video.mp4"
    expect(cover_video.user).to eq user
    expect(cover_video).to be_processing
  end

  it "saves a proposal without a video when the field stays empty" do
    params = proposal_params.deep_merge(
      proposal: { cover_video_attributes: { user_id: user.id, cached_attachment: "" } }
    )

    expect { post proposals_path, params: params }.to change(Proposal, :count).by(1)
    expect(Proposal.last.cover_video).to be nil
  end

  it "saves a cover image and a cover video together" do
    image_setting = projekt_phase.settings.find_or_initialize_by(key: "feature.form.allow_attached_image")
    image_setting.update!(value: "active")
    upload("clippy.jpg", "image/jpeg", relation: "image")
    image_attachment = response.parsed_body["cached_attachment"]
    upload("cover_video.mp4", "video/mp4")
    video_attachment = response.parsed_body["cached_attachment"]

    params = proposal_params.deep_merge(
      proposal: {
        image_attributes: { user_id: user.id, cached_attachment: image_attachment },
        cover_video_attributes: { user_id: user.id, cached_attachment: video_attachment }
      }
    )

    expect { post proposals_path, params: params }.to change(Proposal, :count).by(1)

    proposal = Proposal.last
    expect(proposal.image.attachment.filename.to_s).to eq "clippy.jpg"
    expect(proposal.cover_video.attachment.filename.to_s).to eq "cover_video.mp4"
  end

  describe "the proposal page" do
    let(:proposal) { create(:proposal, projekt_phase: projekt_phase) }

    it "plays the uploaded video at the top of the page" do
      perform_enqueued_jobs do
        CoverVideo.create!(
          cover_videoable: proposal,
          user: proposal.author,
          attachment: Rack::Test::UploadedFile.new(file_fixture("cover_video.mp4"), "video/mp4")
        )
      end

      get proposal_path(proposal)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("dt-detail-hero -video")
      expect(response.body).to match(/<video[^>]*class="cover-video-player"/)
    end
  end

  describe "map popup data" do
    let(:proposal) { create(:proposal, projekt_phase: projekt_phase) }

    def add_cover_video
      CoverVideo.create!(
        cover_videoable: proposal,
        user: proposal.author,
        attachment: Rack::Test::UploadedFile.new(file_fixture("cover_video.mp4"), "video/mp4")
      )
    end

    it "shows a still frame of the video when there is no cover image" do
      perform_enqueued_jobs { add_cover_video }

      get json_data_proposal_path(proposal), as: :json

      expect(response.parsed_body).to include("cover_video" => true)
      expect(response.parsed_body["image_url"]).to be_present
    end

    it "shows the cover image and no play symbol when the proposal has both" do
      image = proposal.build_image(user: proposal.author)
      image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
      image.save!(validate: false)
      perform_enqueued_jobs { add_cover_video }

      get json_data_proposal_path(proposal), as: :json

      expect(response.parsed_body).to include("cover_video" => false)
      expect(response.parsed_body["image_url"]).to end_with "clippy.jpg"
    end

    it "shows no still frame while the video is being converted" do
      add_cover_video

      get json_data_proposal_path(proposal), as: :json

      expect(response.parsed_body).to include("cover_video" => false, "image_url" => nil)
    end
  end
end

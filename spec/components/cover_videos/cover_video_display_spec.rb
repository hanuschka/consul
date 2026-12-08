require "rails_helper"

describe "Cover video display", type: :component do
  let(:proposal) { create(:proposal) }

  def sign_in(user)
    allow(vc_test_controller).to receive(:current_user).and_return(user)
  end

  def add_cover_video(status)
    cover_video = CoverVideo.create!(
      cover_videoable: proposal,
      user: proposal.author,
      attachment: Rack::Test::UploadedFile.new(file_fixture("cover_video.mp4"), "video/mp4")
    )
    cover_video.update_columns(status: status)
    proposal.reload
  end

  def add_image
    image = proposal.build_image(user: proposal.author)
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)
    proposal.reload
  end

  def render_banner
    allow_any_instance_of(ResourcePage::BannerComponent).to receive(:projekt_phase_feature?).and_return(true)
    render_inline(ResourcePage::BannerComponent.new(resource: proposal))
  end

  describe "on the proposal page" do
    before { sign_in(nil) }

    it "shows a player that does not start or load on its own" do
      add_cover_video("ready")

      render_banner

      expect(page).to have_css("video[controls][preload='none'][poster]:not([autoplay]) source[type='video/mp4']")
    end

    it "shows only the video when the proposal also has a cover image" do
      add_image
      add_cover_video("ready")

      render_banner

      expect(page).to have_css("video")
      expect(page).not_to have_css(".resource-page-banner--image")
    end

    it "shows the cover image and a note while the video is being converted" do
      add_image
      add_cover_video("processing")

      render_banner

      expect(page).not_to have_css("video")
      expect(page).to have_css(".resource-page-banner--image")
      expect(page).to have_text "The video is being processed."
    end

    it "shows nothing of a failed video to visitors" do
      add_cover_video("failed")

      render_banner

      expect(page).not_to have_css("video")
      expect(page).not_to have_css(".cover-video-note")
    end

    it "asks the author to upload a failed video again" do
      add_cover_video("failed")
      sign_in(proposal.author)

      render_banner

      expect(page).to have_text "The video could not be processed. Please upload it again via 'Edit'."
    end
  end

  describe "in the proposal list" do
    before { sign_in(nil) }

    it "shows a still frame with a play symbol for a proposal with only a video" do
      add_cover_video("ready")

      render_inline(Proposals::ListItemComponent.new(proposal: proposal))

      expect(page).to have_css(".cover-video-still-frame img.resource-image--main")
      expect(page).to have_css(".cover-video-still-frame .cover-video-play-icon")
      expect(page).not_to have_css("video")
    end

    it "keeps showing the cover image when the proposal also has a video" do
      setting = proposal.projekt_phase.settings.find_or_initialize_by(key: "feature.form.allow_attached_image")
      setting.update!(value: "active")
      add_image
      add_cover_video("ready")

      render_inline(Proposals::ListItemComponent.new(proposal: proposal))

      expect(page).not_to have_css(".cover-video-still-frame")
      expect(page).to have_css("img.resource-image--main")
    end

    it "shows no still frame while the video is being converted" do
      add_cover_video("processing")

      render_inline(Proposals::ListItemComponent.new(proposal: proposal))

      expect(page).not_to have_css(".cover-video-still-frame")
    end
  end
end

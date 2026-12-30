require "rails_helper"

describe CoverVideo do
  let(:proposal) { create(:proposal) }

  def cover_video_with(file, content_type)
    CoverVideo.new(
      cover_videoable: proposal,
      user: proposal.author,
      attachment: Rack::Test::UploadedFile.new(file_fixture(file), content_type)
    )
  end

  it "accepts an MP4 video" do
    expect(cover_video_with("cover_video.mp4", "video/mp4")).to be_valid
  end

  it "is processed after the upload" do
    cover_video = cover_video_with("cover_video.mp4", "video/mp4")
    perform_enqueued_jobs(only: CoverVideos::ProcessJob) { cover_video.save! }

    expect(cover_video.reload).to be_ready
  end

  it "is processed again after a new upload" do
    cover_video = cover_video_with("cover_video.mp4", "video/mp4")
    perform_enqueued_jobs(only: CoverVideos::ProcessJob) { cover_video.save! }
    cover_video.update_columns(status: "failed")

    perform_enqueued_jobs(only: CoverVideos::ProcessJob) do
      cover_video.update!(
        attachment: Rack::Test::UploadedFile.new(file_fixture("cover_video.mp4"), "video/mp4")
      )
    end

    expect(cover_video.reload).to be_ready
  end

  it "rejects a file that is not a video" do
    cover_video = cover_video_with("clippy.pdf", "application/pdf")

    expect(cover_video).not_to be_valid
    expect(cover_video.errors.full_messages)
      .to include "Video has the wrong format. Allowed are MP4, MOV, WebM, M4V."
  end

  it "rejects a video over 100 MB" do
    cover_video = cover_video_with("cover_video.mp4", "video/mp4")
    cover_video.attachment.blob.byte_size = 100.megabytes + 1

    expect(cover_video).not_to be_valid
    expect(cover_video.errors.full_messages)
      .to include "Video is too large. The maximum is 100 MB (about 1 minute)."
  end

  it "requires a file" do
    cover_video = CoverVideo.new(cover_videoable: proposal, user: proposal.author)

    expect(cover_video).not_to be_valid
  end

  describe "on a proposal" do
    it "is saved through the proposal form attributes" do
      blob = ActiveStorage::Blob.create_and_upload!(
        io: file_fixture("cover_video.mp4").open, filename: "cover_video.mp4", content_type: "video/mp4"
      )

      proposal.update!(cover_video_attributes: { user_id: proposal.author.id, cached_attachment: blob.signed_id })

      expect(proposal.reload.cover_video.attachment.filename.to_s).to eq "cover_video.mp4"
    end

    it "ignores an empty upload field" do
      proposal.update!(cover_video_attributes: { user_id: proposal.author.id, cached_attachment: "" })

      expect(proposal.reload.cover_video).to be nil
    end

    it "is removed together with the proposal" do
      cover_video = cover_video_with("cover_video.mp4", "video/mp4")
      cover_video.save!

      proposal.destroy!

      expect(CoverVideo.exists?(cover_video.id)).to be false
    end
  end
end

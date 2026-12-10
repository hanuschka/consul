require "rails_helper"

describe DirectUpload do
  describe "a picture uploaded for an entry" do
    let(:user) { create(:user) }

    def upload_for(resource)
      DirectUpload.new(resource_type: resource.class.name,
                       resource_id: resource.id,
                       resource_relation: "image",
                       attachment: Rack::Test::UploadedFile.new(file_fixture("clippy.jpg"), "image/jpeg"),
                       user: user)
    end

    it "keeps the stored image of an entry while another one is only uploaded" do
      proposal = create(:proposal)
      image = proposal.build_image(user: user)
      image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
      image.save!(validate: false)

      upload = upload_for(proposal)

      expect(upload.relation).to be_new_record
      expect(upload.relation.imageable).to eq proposal
      expect(upload.relation.user).to eq user
      expect(Image.where(id: image.id)).to exist
      expect(Proposal.find(proposal.id).image).to eq image
    end

    it "builds the image of an entry that is not stored yet on the entry itself" do
      upload = upload_for(Proposal.new)

      expect(upload.relation).to be_new_record
      expect(upload.resource.image).to equal upload.relation
    end
  end

  describe "a replacement for a saved file" do
    let(:proposal) { create(:proposal) }

    def upload(relation, fixture, content_type)
      DirectUpload.new(
        resource_type: "Proposal",
        resource_id: proposal.id,
        resource_relation: relation,
        attachment: Rack::Test::UploadedFile.new(file_fixture(fixture), content_type),
        user: proposal.author
      )
    end

    it "keeps the saved cover video while a replacement is uploaded" do
      cover_video = CoverVideo.create!(
        cover_videoable: proposal,
        user: proposal.author,
        attachment: Rack::Test::UploadedFile.new(file_fixture("cover_video.mp4"), "video/mp4")
      )

      direct_upload = upload("cover_video", "cover_video.mp4", "video/mp4")

      expect(direct_upload).to be_valid
      expect(direct_upload.relation.cover_videoable).to eq proposal
      expect(CoverVideo.exists?(cover_video.id)).to be true
    end

    it "keeps the saved cover image while a replacement is uploaded" do
      image = proposal.build_image(user: proposal.author)
      image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
      image.save!(validate: false)

      direct_upload = upload("image", "clippy.jpg", "image/jpeg")
      direct_upload.valid?

      expect(direct_upload.relation.imageable).to eq proposal
      expect(Image.exists?(image.id)).to be true
    end

    describe "saving the form after a replacement upload" do
      def uploaded_blob(fixture, content_type)
        direct_upload = upload(fixture == "cover_video.mp4" ? "cover_video" : "image", fixture, content_type)
        direct_upload.save_attachment
        direct_upload.relation.attachment.blob.signed_id
      end

      it "replaces the saved cover video" do
        cover_video = CoverVideo.create!(
          cover_videoable: proposal,
          user: proposal.author,
          attachment: Rack::Test::UploadedFile.new(file_fixture("cover_video.mp4"), "video/mp4")
        )
        old_blob = cover_video.reload.attachment.blob
        cached_attachment = uploaded_blob("cover_video.mp4", "video/mp4")

        proposal.reload.update!(cover_video_attributes: { id: cover_video.id, cached_attachment: cached_attachment })

        expect(proposal.reload.cover_video.attachment.blob).not_to eq old_blob
        expect(proposal.cover_video.id).to eq cover_video.id
      end

      it "replaces the saved cover image" do
        image = proposal.build_image(user: proposal.author)
        image.attachment.attach(io: file_fixture("clippy.png").open, filename: "clippy.png")
        image.save!(validate: false)
        cached_attachment = uploaded_blob("clippy.jpg", "image/jpeg")

        proposal.reload.update!(image_attributes: { id: image.id, cached_attachment: cached_attachment })

        expect(proposal.reload.image.attachment.filename.to_s).to eq "clippy.jpg"
      end
    end
  end
end

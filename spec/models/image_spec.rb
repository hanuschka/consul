require "rails_helper"

describe Image do
  describe "file checks" do
    let(:poll) { create(:poll) }

    def avif_blob
      ActiveStorage::Blob.create_and_upload!(
        io: file_fixture("clippy.png").open,
        filename: "banner.avif",
        content_type: "image/avif",
        identify: false
      )
    end

    it "lets a stored file the upload path allowed keep its own fields editable" do
      image = poll.build_image(user: create(:user))
      image.attachment.attach(avif_blob)
      image.save!(validate: false)

      image.reload.ai_generated = true

      expect(image.save).to be true
    end

    it "refuses a new file outside the accepted content types" do
      image = poll.build_image(user: create(:user))
      image.attachment.attach(avif_blob)

      expect(image).not_to be_valid
      expect(image.errors[:attachment]).to be_present
    end
  end
end

require "rails_helper"

describe DirectUpload do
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

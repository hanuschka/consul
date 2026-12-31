require "rails_helper"

describe "Files of saved drafts in the file overviews", :saved_drafts, type: :request do
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(create(:administrator).user)
  end

  def picture_of(imageable, title)
    Image.create!(imageable: imageable, user: create(:user), title: title,
                  attachment: fixture_file_upload("clippy.jpg"))
  end

  def paper_of(documentable, title)
    Document.create!(documentable: documentable, user: create(:user), title: title,
                     attachment: fixture_file_upload("empty.pdf"))
  end

  SavedDraftsHelpers::KINDS.each do |name, kind|
    describe "of #{name}" do
      let(:draft) { saved_draft(draft_phase_for(kind)) }
      let(:published) { create(kind) }
      let!(:draft_image) { picture_of(draft, "Draft picture") }
      let!(:draft_document) { paper_of(draft, "Draft paper") }

      before do
        picture_of(published, "Published picture")
        paper_of(published, "Published paper")
      end

      it "are left out of the lists until the contribution is handed in" do
        get adm_maintenance_resource_images_path

        expect(response.body).to include "Published picture"
        expect(response.body).not_to include "Draft picture"

        get adm_maintenance_resource_documents_path

        expect(response.body).to include "Published paper"
        expect(response.body).not_to include "Draft paper"

        UserResources::PublishService.call(draft)
        get adm_maintenance_resource_images_path
        expect(response.body).to include "Draft picture"
        get adm_maintenance_resource_documents_path
        expect(response.body).to include "Draft paper"
      end

      it "cannot be opened, changed or deleted by their address either" do
        get adm_maintenance_resource_image_path(draft_image)
        expect(response.body).not_to include "Draft picture"

        get adm_maintenance_resource_document_path(draft_document)
        expect(response.body).not_to include "Draft paper"

        patch adm_maintenance_resource_image_path(draft_image), params: { image: { title: "Another title" }}
        delete adm_maintenance_resource_image_path(draft_image)

        expect(draft_image.reload.title).to eq "Draft picture"
      end
    end
  end

  it "keeps files that belong to nothing in the lists" do
    image = picture_of(create(:proposal), "Left behind")
    image.update_columns(imageable_type: nil, imageable_id: nil)

    get adm_maintenance_resource_images_path

    expect(response.body).to include "Left behind"
  end
end

require "rails_helper"

describe "Adm point of interest categories", type: :request do
  let(:phase) { create(:point_of_interest_phase) }
  let(:projekt) { phase.projekt }
  let(:actor) { create(:administrator).user }
  let(:categories_path) { projekt_point_of_interest_categories_adm_projekts_phase_path(phase) }
  let(:valid_attributes) { { name: "Playgrounds", color: "#3366CC", icon: "tree" } }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(actor)
  end

  def create_category(**attributes)
    post adm_projekts_phase_projekt_point_of_interest_categories_path(phase),
         params: { projekt_point_of_interest_category: valid_attributes.merge(attributes) }
  end

  def update_category(category, **attributes)
    patch adm_projekts_phase_projekt_point_of_interest_category_path(phase, category),
          params: { projekt_point_of_interest_category: attributes }
  end

  def image_upload(file_name, content_type)
    Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files", file_name), content_type)
  end

  def manager_user(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  def create_category_record(**attributes)
    ProjektPointOfInterestCategory.create!(valid_attributes.merge(projekt_phase: phase).merge(attributes))
  end

  describe "creating a category" do
    it "adds the category to the phase" do
      expect { create_category }.to change { phase.projekt_point_of_interest_categories.count }.by(1)

      expect(response).to redirect_to categories_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_point_of_interest_categories.create.success")
      expect(phase.projekt_point_of_interest_categories.last)
        .to have_attributes(name: "Playgrounds", color: "#3366CC", icon: "tree")
    end

    it "shows the form again with status 200 without a name" do
      expect { create_category(name: "") }.not_to change(ProjektPointOfInterestCategory, :count)

      # pins today's behaviour: the form is re-rendered with 200, not 422
      expect(response).to have_http_status(:ok)
    end

    it "accepts a PNG icon image" do
      create_category(icon_image: image_upload("clippy.png", "image/png"))

      expect(response).to redirect_to categories_path
      expect(phase.projekt_point_of_interest_categories.last.icon_image).to be_attached
    end

    it "accepts a JPEG icon image" do
      create_category(icon_image: image_upload("clippy.jpg", "image/jpeg"))

      expect(response).to redirect_to categories_path
      expect(phase.projekt_point_of_interest_categories.last.icon_image).to be_attached
    end

    it "does not save an icon image of another type" do
      begin
        create_category(icon_image: image_upload("clippy.pdf", "application/pdf"))
      rescue StandardError
        # the re-rendered form is not part of this example, only that nothing is saved
        nil
      end

      expect(ProjektPointOfInterestCategory.count).to eq 0
    end
  end

  describe "updating a category" do
    let!(:category) { create_category_record }

    it "saves the new name and color" do
      update_category(category, name: "Sports grounds", color: "#CC3366")

      expect(response).to redirect_to categories_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_point_of_interest_categories.update.success")
      expect(category.reload).to have_attributes(name: "Sports grounds", color: "#CC3366")
    end

    it "shows the form again with status 200 without a name" do
      update_category(category, name: "")

      # pins today's behaviour: the form is re-rendered with 200, not 422
      expect(response).to have_http_status(:ok)
      expect(category.reload.name).to eq "Playgrounds"
    end

    context "when the category is backed by a Masterportal collection" do
      let(:collection) do
        MasterportalCollection.create!(projekt_phase: phase, collection_id: "playgrounds", name: "Playgrounds")
      end
      let!(:category) { create_category_record(masterportal_collection: collection) }

      it "can still be edited" do
        update_category(category, name: "Sports grounds")

        # pins today's behaviour: the controller has no collection_backed? guard
        expect(response).to redirect_to categories_path
        expect(category.reload.name).to eq "Sports grounds"
        expect(category).to be_collection_backed
      end
    end
  end

  describe "deleting a category" do
    let!(:category) { create_category_record }

    it "removes a category without pins" do
      expect { delete adm_projekts_phase_projekt_point_of_interest_category_path(phase, category) }
        .to change(ProjektPointOfInterestCategory, :count).by(-1)

      expect(response).to redirect_to categories_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.projekt_point_of_interest_categories.destroy.success")
    end

    it "keeps a category with pins and says why" do
      ProjektPointOfInterestPin.create!(projekt_phase: phase, projekt_point_of_interest_category: category,
                                        author: create(:user))

      expect { delete adm_projekts_phase_projekt_point_of_interest_category_path(phase, category) }
        .not_to change(ProjektPointOfInterestCategory, :count)

      expect(response).to redirect_to categories_path
      expect(flash[:alert]).to eq I18n.t("adm.projekts.projekt_point_of_interest_categories.destroy.has_pins")
    end
  end

  describe "access" do
    let!(:category) { create_category_record }

    context "as a projekt manager with manage on the projekt" do
      let(:actor) { manager_user(:manage) }

      it "may delete a category" do
        expect { delete adm_projekts_phase_projekt_point_of_interest_category_path(phase, category) }
          .to change(ProjektPointOfInterestCategory, :count).by(-1)
      end
    end

    context "as a projekt manager with another permission only" do
      let(:actor) { manager_user(:moderate) }

      it "is redirected" do
        expect { delete adm_projekts_phase_projekt_point_of_interest_category_path(phase, category) }
          .not_to change(ProjektPointOfInterestCategory, :count)

        expect(response).to redirect_to root_path
      end
    end

    context "as a plain user" do
      let(:actor) { create(:user) }

      it "is redirected" do
        expect { create_category(name: "Other") }.not_to change(ProjektPointOfInterestCategory, :count)

        expect(response).to redirect_to root_path
      end
    end
  end
end

require "rails_helper"

describe "Adm projekt labels", type: :request do
  let(:phase) { create(:proposal_phase) }
  let(:projekt) { phase.projekt }
  let(:actor) { create(:administrator).user }
  let(:labels_path) { projekt_labels_adm_projekts_phase_path(phase) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    login_as(actor)
  end

  def create_label(**attributes)
    post adm_projekts_phase_labels_path(phase), params: { projekt_label: attributes }
  end

  def update_label(label, **attributes)
    patch adm_projekts_phase_label_path(phase, label), params: { projekt_label: attributes }
  end

  def manager_user(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  describe "creating a label" do
    it "adds the label to the phase" do
      expect { create_label(name: "Parks", icon: "tree") }.to change { phase.projekt_labels.count }.by(1)

      expect(response).to redirect_to labels_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.labels.create.success")
      expect(phase.projekt_labels.last).to have_attributes(name: "Parks", icon: "tree")
    end

    it "shows the form again with status 200 for an invalid icon" do
      expect { create_label(name: "Parks", icon: "Not An Icon!") }.not_to change(ProjektLabel, :count)

      # pins today's behaviour: the form is re-rendered with 200, not 422
      expect(response).to have_http_status(:ok)
    end
  end

  describe "updating a label" do
    let!(:label) { ProjektLabel.create!(projekt_phase: phase, name: "Parks", icon: "tree") }

    it "saves the new name and icon" do
      update_label(label, name: "Green areas", icon: "leaf")

      expect(response).to redirect_to labels_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.labels.update.success")
      expect(label.reload).to have_attributes(name: "Green areas", icon: "leaf")
    end

    it "shows the form again with status 200 for an invalid icon" do
      update_label(label, name: "Green areas", icon: "Not An Icon!")

      # pins today's behaviour: the form is re-rendered with 200, not 422
      expect(response).to have_http_status(:ok)
      expect(label.reload).to have_attributes(name: "Parks", icon: "tree")
    end

    context "when the label is backed by a Masterportal collection" do
      let(:collection) do
        MasterportalCollection.create!(projekt_phase: phase, collection_id: "parks", name: "Parks")
      end
      let!(:label) do
        ProjektLabel.create!(projekt_phase: phase, name: "Parks", icon: "tree", masterportal_collection: collection)
      end

      it "can still be edited" do
        update_label(label, name: "Green areas")

        # pins today's behaviour: the controller has no collection_backed? guard
        expect(response).to redirect_to labels_path
        expect(label.reload.name).to eq "Green areas"
        expect(label).to be_collection_backed
      end
    end
  end

  describe "deleting a label" do
    let!(:label) { ProjektLabel.create!(projekt_phase: phase, name: "Parks", icon: "tree") }

    it "removes the label" do
      expect { delete adm_projekts_phase_label_path(phase, label) }.to change(ProjektLabel, :count).by(-1)

      expect(response).to redirect_to labels_path
      expect(flash[:notice]).to eq I18n.t("adm.projekts.labels.destroy.success")
    end

    it "removes the labelings of contributions" do
      proposal = create(:proposal, projekt_phase: phase)
      ProjektLabeling.create!(projekt_label: label, labelable: proposal)

      expect { delete adm_projekts_phase_label_path(phase, label) }.to change(ProjektLabeling, :count).by(-1)

      expect(proposal.reload.projekt_labels).to be_empty
    end
  end

  describe "access" do
    let!(:label) { ProjektLabel.create!(projekt_phase: phase, name: "Parks", icon: "tree") }

    context "as a projekt manager with manage on the projekt" do
      let(:actor) { manager_user(:manage) }

      it "may delete a label" do
        expect { delete adm_projekts_phase_label_path(phase, label) }.to change(ProjektLabel, :count).by(-1)
      end
    end

    context "as a projekt manager with another permission only" do
      let(:actor) { manager_user(:moderate) }

      it "is redirected" do
        expect { delete adm_projekts_phase_label_path(phase, label) }.not_to change(ProjektLabel, :count)

        expect(response).to redirect_to root_path
      end
    end

    context "as a plain user" do
      let(:actor) { create(:user) }

      it "is redirected" do
        expect { create_label(name: "Parks", icon: "tree") }.not_to change(ProjektLabel, :count)

        expect(response).to redirect_to root_path
      end
    end
  end
end

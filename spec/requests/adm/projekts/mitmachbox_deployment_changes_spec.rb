require "rails_helper"

# Changing and ending a box's deployment, the guard against another survey's
# deployment (the platform's deployments API is org-wide) and who may act.
# Ported from the CON-3551 coverage of the deployments controller.
describe "Adm Mitmachbox deployment changes", type: :request do
  let(:phase) { create(:mitmachbox_phase) }
  let(:projekt) { phase.projekt }
  let(:actor) { create(:administrator).user }
  let(:configured) { true }
  let(:deployment) { { "id" => 5, "survey_id" => phase.mitmachbox_survey_id, "location" => "Rathaus" } }

  let(:deployments) do
    instance_double(Mitmachbox::Resources::Deployments, find: deployment, create: {}, update: {}, delete: {})
  end
  let(:client) { instance_double(Mitmachbox::Client, deployments: deployments) }
  let(:deployments_tab) { mitmachbox_deployments_adm_projekts_phase_path(phase) }
  let(:overview_tab) { mitmachbox_overview_adm_projekts_phase_path(phase) }

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(configured)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(actor)
  end

  def manager_user(*permissions)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    manager.user
  end

  def location_only(value)
    satisfy { |attributes| attributes == { location: value } }
  end

  def not_found_alert
    I18n.t("adm.projekts.mitmachbox.errors.not_found")
  end

  describe "changing a deployment" do
    it "sends the location only" do
      patch adm_projekts_phase_mitmachbox_deployment_path(phase, 5),
            params: { deployment: { assignment_id: "99", location: "Foyer" } }

      expect(deployments).to have_received(:update).with(5, location_only("Foyer"))
      expect(response).to redirect_to deployments_tab
      expect(flash[:notice]).to eq I18n.t("adm.projekts.mitmachbox.deployments.updated")
    end

    it "clears the location when the field is blank" do
      patch adm_projekts_phase_mitmachbox_deployment_path(phase, 5), params: { deployment: { location: "" } }

      expect(deployments).to have_received(:update).with(5, location_only(nil))
    end
  end

  describe "ending a deployment" do
    it "deletes it on the platform" do
      delete adm_projekts_phase_mitmachbox_deployment_path(phase, 5)

      expect(deployments).to have_received(:delete).with(5)
      expect(response).to redirect_to deployments_tab
      expect(flash[:notice]).to eq I18n.t("adm.projekts.mitmachbox.deployments.ended")
    end
  end

  describe "a deployment of another survey" do
    let(:deployment) { { "id" => 5, "survey_id" => 99, "location" => "Elsewhere" } }

    it "cannot be changed" do
      patch adm_projekts_phase_mitmachbox_deployment_path(phase, 5),
            params: { deployment: { location: "Foyer" } }

      expect(deployments).not_to have_received(:update)
      expect(response).to redirect_to deployments_tab
      expect(flash[:alert]).to eq not_found_alert
    end

    it "cannot be ended" do
      delete adm_projekts_phase_mitmachbox_deployment_path(phase, 5)

      expect(deployments).not_to have_received(:delete)
      expect(response).to redirect_to deployments_tab
      expect(flash[:alert]).to eq not_found_alert
    end
  end

  describe "without a usable survey" do
    context "when the Mitmachbox integration is not configured" do
      let(:configured) { false }

      it "sends the manager to the overview and does nothing" do
        delete adm_projekts_phase_mitmachbox_deployment_path(phase, 5)

        expect(response).to redirect_to overview_tab
        expect(Mitmachbox::Client).not_to have_received(:new)
      end
    end

    context "when the phase has no remote survey yet" do
      let(:phase) { create(:mitmachbox_phase, mitmachbox_survey_id: nil) }

      it "sends the manager to the overview and does nothing" do
        post adm_projekts_phase_mitmachbox_deployments_path(phase),
             params: { deployment: { assignment_id: "12", location: "Rathaus" } }

        expect(response).to redirect_to overview_tab
        expect(deployments).not_to have_received(:create)
      end
    end
  end

  describe "access" do
    context "as a projekt manager with manage on the projekt" do
      let(:actor) { manager_user(:manage) }

      it "may end a deployment" do
        delete adm_projekts_phase_mitmachbox_deployment_path(phase, 5)

        expect(deployments).to have_received(:delete).with(5)
      end
    end

    context "as a projekt manager with another permission only" do
      let(:actor) { manager_user(:moderate) }

      it "is redirected" do
        delete adm_projekts_phase_mitmachbox_deployment_path(phase, 5)

        expect(response).to redirect_to root_path
        expect(deployments).not_to have_received(:delete)
      end
    end

    context "as a plain user" do
      let(:actor) { create(:user) }

      it "is redirected" do
        delete adm_projekts_phase_mitmachbox_deployment_path(phase, 5)

        expect(response).to redirect_to root_path
        expect(deployments).not_to have_received(:delete)
      end
    end
  end
end

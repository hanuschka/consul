require "rails_helper"

describe "Proposals CSV export on the public pages", type: :request do
  let(:projekt_phase) { create(:proposal_phase, active: true) }
  let(:projekt) { projekt_phase.projekt }

  before do
    set_setting("process.proposals", true)
    create(:proposal, projekt_phase: projekt_phase, title: "Mehr Bänke im Park")
  end

  def sign_in_as_manager_of(managed_projekt)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, :manage, projekt: managed_projekt, projekt_manager: manager)
    login_as(manager.user)
  end

  describe "list of all proposals" do
    def export
      get proposals_path(format: :csv)
    end

    it "gives a signed-out visitor no CSV" do
      export

      expect(response).to redirect_to(proposals_path)
      expect(response.body).not_to include "Mehr Bänke im Park"
    end

    it "gives a regular citizen no CSV" do
      login_as(create(:user))

      export

      expect(response).to redirect_to(proposals_path)
      expect(response.body).not_to include "Mehr Bänke im Park"
    end

    it "gives a projekt manager of the projekt no CSV either" do
      sign_in_as_manager_of(projekt)

      export

      expect(response).to redirect_to(proposals_path)
    end

    it "lets an administrator download it" do
      login_as(create(:administrator).user)

      export

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "text/csv"
    end
  end

  describe "phase tab on the projekt page" do
    let(:tab_on_page) do
      page_path(projekt.page.slug, projekt_phase_id: projekt_phase.id, anchor: "projekt-footer")
    end

    def export
      get projekt_phase_footer_tab_page_path(projekt.page, projekt_phase, format: :csv)
    end

    it "sends a regular citizen back to the projekt page" do
      login_as(create(:user))

      export

      expect(response).to redirect_to(tab_on_page)
      expect(response.body).not_to include "Mehr Bänke im Park"
    end

    it "sends a projekt manager of another projekt back to the projekt page" do
      sign_in_as_manager_of(create(:projekt))

      export

      expect(response).to redirect_to(tab_on_page)
    end

    it "lets a projekt manager who manages the projekt download the proposals" do
      sign_in_as_manager_of(projekt)

      export

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "text/csv"
      expect(response.body).to include "Mehr Bänke im Park"
    end
  end
end

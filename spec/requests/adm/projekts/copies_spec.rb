require "rails_helper"

describe "Adm projekt copies", type: :request do
  let(:source) { create(:projekt, name: "Radweg Nord") }

  def latest_copy
    Projekt.find_by!(copied_from_projekt_id: source.id)
  end

  describe "starting a copy" do
    it "creates an inactive copy at once and copies the rest in the background" do
      login_as(create(:administrator).user)

      expect { post copy_adm_projekts_projekt_path(source) }.to have_enqueued_job(Projekts::CopyJob)

      copy = latest_copy
      expect(copy).to have_attributes(activated: false, copy_status: "processing")
      expect(Projekts::CopyJob).to have_been_enqueued.with(source.id, copy.id)
      expect(response).to redirect_to(adm_projekts_root_path)
    end

    it "is open to a projekt manager who may manage the projekt, who then gets every permission on the copy" do
      assignment = create(:projekt_manager_assignment, :manage, projekt: source)
      login_as(assignment.projekt_manager.user)

      post copy_adm_projekts_projekt_path(source)

      copied = latest_copy.projekt_manager_assignments.find_by!(projekt_manager: assignment.projekt_manager)
      expect(copied.permissions).to match_array ProjektManagerAssignment::ACCEPTABLE_PERMISSIONS
    end

    it "is refused to a projekt manager without the right to manage the projekt" do
      create(:projekt_manager_assignment, :moderate, projekt: source)
      login_as(source.projekt_manager_assignments.sole.projekt_manager.user)

      expect { post copy_adm_projekts_projekt_path(source) }.not_to change { Projekt.count }
      expect(response).to redirect_to(root_path)
    end
  end

  describe "the status of a copy" do
    before { login_as(create(:administrator).user) }

    def status_of(copy)
      get copy_status_adm_projekts_projekt_path(copy)
      response.parsed_body
    end

    it "reports a running copy without a page to go to" do
      copy = create(:projekt, copy_status: "processing")

      expect(status_of(copy)).to eq("status" => "processing", "redirect_url" => nil)
    end

    it "sends the admin to the projekt list once the copy is done" do
      copy = create(:projekt, copy_status: "completed")

      expect(status_of(copy)).to eq("status" => "completed",
                                    "redirect_url" => adm_projekts_root_path(finished_copy: copy.id))
    end

    it "reports a copy that has been running for more than 30 minutes as failed" do
      running = create(:projekt, copy_status: "processing")
      stalled = create(:projekt, copy_status: "processing")
      running.update_column(:updated_at, 29.minutes.ago)
      stalled.update_column(:updated_at, 31.minutes.ago)

      expect(status_of(running)["status"]).to eq "processing"
      expect(status_of(stalled)).to eq("status" => "failed",
                                       "redirect_url" => adm_projekts_root_path(finished_copy: stalled.id))
    end

    it "reports a projekt that was never copied as completed" do
      expect(status_of(source)["status"]).to eq "completed"
    end
  end
end

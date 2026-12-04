require "rails_helper"

describe "Projekt home in /adm", type: :request do
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def counters
    controller.instance_variable_get(:@stats).map { |stat| stat[:value] }
  end

  def manager_of(*projekts)
    manager = create(:projekt_manager)
    projekts.each { |projekt| create(:projekt_manager_assignment, :manage, projekt: projekt, projekt_manager: manager) }
    manager.user
  end

  it "counts only the projects a manager sees" do
    assignment = create(:projekt_manager_assignment, :manage)
    create(:projekt)
    login_as(assignment.projekt_manager.user)

    get adm_projekts_root_path

    expect(response).to have_http_status(:ok)
    expect(controller.instance_variable_get(:@stats).first[:value]).to eq 1
  end

  context "with projects of every state on the platform" do
    let!(:current) { create(:projekt) }
    let!(:expired) { create(:projekt, total_duration_start: 2.months.ago, total_duration_end: 1.month.ago) }
    let!(:draft) { create(:projekt, :deactivated) }

    before { create(:projekt) }

    it "shows 0 in every counter to a manager without projects" do
      login_as(create(:projekt_manager).user)

      get adm_projekts_root_path

      expect(response).to have_http_status(:ok)
      expect(counters).to eq [0, 0, 0, 0]
    end

    it "counts the two projects a manager is assigned to" do
      login_as(manager_of(current, expired))

      get adm_projekts_root_path

      expect(counters).to eq [2, 1, 1, 0]
    end

    it "shows the platform totals to administrators and managers of all projects" do
      platform = Projekt.regular
      totals = [platform.count, platform.current.count, platform.expired.count, platform.not_activated.count]

      [create(:administrator).user, create(:projekt_manager, :manage_all).user].each do |user|
        login_as(user)

        get adm_projekts_root_path

        expect(counters).to eq totals
      end
    end
  end
end

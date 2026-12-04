require "rails_helper"

describe "Projekt home in /adm", type: :request do
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  it "counts only the projects a manager sees" do
    assignment = create(:projekt_manager_assignment, :manage)
    create(:projekt)
    login_as(assignment.projekt_manager.user)

    get adm_projekts_root_path

    expect(response).to have_http_status(:ok)
    expect(controller.instance_variable_get(:@stats).first[:value]).to eq 1
  end
end

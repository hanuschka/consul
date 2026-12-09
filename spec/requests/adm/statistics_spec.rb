require "rails_helper"

describe "Statistics in /adm", type: :request do
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  it "shows the statistics to an administrator" do
    login_as(create(:administrator).user)

    get adm_statistics_path

    expect(response).to have_http_status(:ok)
  end

  it "refuses a project manager" do
    login_as(create(:projekt_manager_assignment, :manage).projekt_manager.user)

    get adm_statistics_path

    expect(response).to redirect_to(root_path)
  end

  it "refuses the user chart data to a project manager" do
    login_as(create(:projekt_manager, :manage_all).user)

    get adm_statistics_path(format: :json)

    expect(response).to redirect_to(root_path)
  end
end

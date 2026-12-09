require "rails_helper"

describe "The API client list and API request log in /adm", type: :request do
  include ApiClientHelper

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  describe "API client list" do
    it "refuses a signed-in user who is not an administrator" do
      login_as(create(:user))

      get adm_api_clients_path

      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq(I18n.t("adm.not_authorized"))
    end

    it "shows the list to an administrator" do
      create_api_client(name: "Stadtportal Sync")
      login_as(create(:administrator).user)

      get adm_api_clients_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Stadtportal Sync")
    end
  end

  describe "API request log" do
    it "refuses a signed-in user who is not an administrator" do
      login_as(create(:user))

      get adm_api_request_logs_path

      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq(I18n.t("adm.not_authorized"))
    end

    it "shows the log to an administrator" do
      ApiRequestLog.create!(
        http_method: "GET",
        request_path: "/api/v1/projekts/logged-path",
        response_status: 200
      )
      login_as(create(:administrator).user)

      get adm_api_request_logs_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("/api/v1/projekts/logged-path")
    end
  end
end

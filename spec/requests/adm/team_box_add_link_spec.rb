require "rails_helper"

describe "Add link in the team box of the /adm section start pages", type: :request do
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    Setting["process.budgets"] = true
  end

  def add_link
    expect(response).to have_http_status(:ok)
    Nokogiri::HTML(response.body).at_css("a.adm-team-add")
  end

  sections = {
    "Mängelmelder" => {
      start_page: :adm_deficiency_reports_root_path,
      team_page: :adm_deficiency_reports_officers_path,
      member: -> { create(:deficiency_report_officer) }
    },
    "ideas" => {
      start_page: :adm_ideas_root_path,
      team_page: :adm_ideas_officers_path,
      member: -> { Idea::Officer.create!(user: create(:user)) }
    },
    "municipal plans" => {
      start_page: :adm_municipal_plans_root_path,
      team_page: :adm_municipal_plans_officers_path,
      member: -> { create(:municipal_plan_officer) }
    },
    "landing pages" => {
      start_page: :adm_landing_pages_root_path,
      team_page: :new_adm_landing_pages_manager_path,
      member: -> { create(:landing_page_manager) }
    },
    "moderation" => {
      start_page: :adm_moderation_root_path,
      team_page: :new_adm_moderator_path,
      member: -> { create(:moderator) }
    },
    "valuation" => {
      start_page: :adm_valuation_root_path,
      team_page: :new_adm_valuator_path,
      member: -> { create(:valuator) }
    }
  }

  sections.each do |name, section|
    context "in #{name}" do
      let!(:member) { instance_exec(&section[:member]) }

      it "is hidden from a team member who may not manage the team" do
        login_as(member.user)

        get public_send(section[:start_page])

        expect(add_link).to be_nil
      end

      it "leads an administrator to the team page" do
        login_as(create(:administrator).user)

        get public_send(section[:start_page])

        expect(add_link["href"]).to eq(public_send(section[:team_page]))
      end
    end
  end

  it "is shown to a Mängelmelder officer who manages all reports" do
    login_as(create(:deficiency_report_officer, manage_all: true).user)

    get adm_deficiency_reports_root_path

    expect(add_link["href"]).to eq(adm_deficiency_reports_officers_path)
  end
end

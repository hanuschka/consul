require "rails_helper"

describe "Vorhabenliste officers with management rights", type: :request do
  let(:admin) { create(:administrator).user }
  let(:manager) { create(:municipal_plan_officer, manage_all: true) }
  let(:officer) { create(:municipal_plan_officer) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    Setting["process.municipal_plans"] = true
    Setting["municipal_plans.officers_see_all"] = false
    Setting["municipal_plans.auto_archive"] = false
    Setting["municipal_plans.procedure_steps"] = false
    Setting["adm.municipal_plans.intro_text"] = ""
    Setting["adm.municipal_plans.notice_message"] = ""
    Setting["adm.municipal_plans.notice_active"] = ""
  end

  describe "the user predicate" do
    it "is true only for an officer with management rights" do
      expect(manager.user.municipal_plan_manager?).to be true
      expect(officer.user.municipal_plan_manager?).to be false
      expect(create(:user).municipal_plan_manager?).to be false
    end
  end

  describe "the area pages" do
    it "opens configuration, dashboard, contact persons, team, groups and categories to a manager" do
      Setting["municipal_plans.procedure_steps"] = true
      login_as(manager.user)

      [
        adm_municipal_plans_settings_path,
        dashboard_adm_municipal_plans_settings_path,
        contact_persons_adm_municipal_plans_settings_path,
        new_adm_municipal_plans_contact_person_path,
        adm_municipal_plans_officers_path,
        adm_municipal_plans_officer_groups_path,
        adm_municipal_plans_topics_path,
        adm_municipal_plans_procedure_steps_path
      ].each do |path|
        get path
        expect(response).to have_http_status(:ok), "expected #{path} to open, got #{response.status}"
      end
    end

    it "keeps a plain officer away from configuration and team" do
      login_as(officer.user)

      [
        adm_municipal_plans_settings_path,
        dashboard_adm_municipal_plans_settings_path,
        adm_municipal_plans_officers_path
      ].each do |path|
        get path
        expect(response).to redirect_to(adm_root_path)
      end
    end
  end

  describe "the Vorhaben" do
    let!(:foreign_plan) { create(:municipal_plan, responsible: officer) }

    it "shows a manager every Vorhaben, also those of other officers" do
      login_as(manager.user)

      get adm_municipal_plans_municipal_plan_path(foreign_plan)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(foreign_plan.title)
    end

    it "lets a manager release a Vorhaben of another officer" do
      login_as(manager.user)

      patch release_adm_municipal_plans_municipal_plan_path(foreign_plan)

      expect(foreign_plan.reload).to be_published
    end

    it "lets a manager delete a Vorhaben" do
      login_as(manager.user)

      expect { delete adm_municipal_plans_municipal_plan_path(foreign_plan) }
        .to change { MunicipalPlan.exists?(foreign_plan.id) }.from(true).to(false)
    end

    it "keeps turning a Vorhaben into a Projekt with the administrators" do
      published = create(:municipal_plan, :published, responsible: officer, version: "1.0")

      policy = Adm::MunicipalPlans::MunicipalPlanPolicy

      expect(policy.new(manager.user, published).convert?).to be false
      expect(policy.new(admin, published).convert?).to be true
    end
  end

  describe "settings" do
    it "lets a manager change the settings of the area but not switch the module" do
      area_setting = Setting.find_by!(key: "municipal_plans.officers_see_all")
      dashboard_setting = Setting.find_by!(key: "adm.municipal_plans.intro_text")
      module_switch = Setting.find_by!(key: "process.municipal_plans")

      expect(Adm::SettingPolicy.new(manager.user, area_setting).update?).to be true
      expect(Adm::SettingPolicy.new(manager.user, dashboard_setting).update?).to be true
      expect(Adm::SettingPolicy.new(manager.user, module_switch).update?).to be false
      expect(Adm::SettingPolicy.new(officer.user, area_setting).update?).to be false
    end
  end

  describe "granting management rights" do
    it "is switched on and off by an administrator in the team table" do
      login_as(admin)

      patch toggle_manage_all_adm_municipal_plans_officer_path(officer), as: :turbo_stream

      expect(response).to have_http_status(:ok)
      expect(officer.reload.manage_all).to be true

      patch toggle_manage_all_adm_municipal_plans_officer_path(officer), as: :turbo_stream

      expect(officer.reload.manage_all).to be false
    end

    it "is refused to a plain officer" do
      other = create(:municipal_plan_officer)
      login_as(officer.user)

      patch toggle_manage_all_adm_municipal_plans_officer_path(other), as: :turbo_stream

      expect(other.reload.manage_all).to be false
    end

    it "shows the column in the team table" do
      login_as(admin)
      officer

      get adm_municipal_plans_officers_path

      expect(response.body).to include(I18n.t("adm.municipal_plans.officers.index.table.manage_all"))
      expect(response.body).to include(toggle_manage_all_adm_municipal_plans_officer_path(officer))
    end
  end
end

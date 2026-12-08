require "rails_helper"

describe Adm::SettingPolicy do
  def setting(key)
    Setting.new(key: key)
  end

  def may_update?(user, key)
    described_class.new(user, setting(key)).update?
  end

  it "lets an administrator change any setting" do
    administrator = create(:administrator).user

    expect(may_update?(administrator, "feature.budgets")).to be true
    expect(may_update?(administrator, "projekts.example")).to be true
    expect(may_update?(administrator, "municipal_plans.officers_see_all")).to be true
  end

  it "lets a projekt manager change the settings of the projekts section" do
    manager = create(:projekt_manager).user

    expect(may_update?(manager, "projekts.example")).to be true
    expect(may_update?(manager, "adm.projekts.example")).to be true
  end

  it "does not let a projekt manager change settings outside the projekts section" do
    manager = create(:projekt_manager, :manage_all).user

    expect(may_update?(manager, "feature.budgets")).to be false
    expect(may_update?(manager, "ideas.example")).to be false
  end

  it "lets an idea manager change the settings of the ideas section only" do
    manager = create(:idea_manager).user

    expect(may_update?(manager, "ideas.example")).to be true
    expect(may_update?(manager, "projekts.example")).to be false
  end

  it "lets only an administrator change the settings of the municipal plans section" do
    officer = create(:municipal_plan_officer).user

    expect(may_update?(officer, "municipal_plans.officers_see_all")).to be false
  end

  it "does not let a citizen change any setting" do
    citizen = create(:user)

    expect(may_update?(citizen, "projekts.example")).to be false
    expect(may_update?(citizen, "feature.budgets")).to be false
  end
end

require "rails_helper"

describe Adm::SiteCustomization::EmailTemplatePolicy do
  let(:phase) { create(:projekt_phase) }
  let(:global_template) do
    SiteCustomization::EmailTemplate.new(mailer_class: "Mailer", mailer_action: "comment")
  end
  let(:phase_template) do
    SiteCustomization::EmailTemplate.new(projekt_phase: phase, mailer_class: "Mailer", mailer_action: "comment")
  end
  let(:deficiency_report_template) do
    mailer_class, mailer_action = SiteCustomization::EmailTemplate::DEFICIENCY_REPORT_EMAIL_TEMPLATES.first
    SiteCustomization::EmailTemplate.new(mailer_class: mailer_class, mailer_action: mailer_action)
  end

  def manager_with(permission, on:)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, permission, projekt: on, projekt_manager: manager)
    manager.user
  end

  def may_edit?(user, template)
    described_class.new(user, template).update?
  end

  describe "global templates" do
    it "can be listed and changed by an administrator" do
      administrator = create(:administrator).user

      expect(described_class.new(administrator, SiteCustomization::EmailTemplate).index?).to be true
      expect(may_edit?(administrator, global_template)).to be true
    end

    it "cannot be listed or changed by a super projekt manager" do
      manager = create(:projekt_manager, :manage_all).user

      expect(described_class.new(manager, SiteCustomization::EmailTemplate).index?).to be false
      expect(may_edit?(manager, global_template)).to be false
    end
  end

  describe "templates of a phase" do
    it "can be changed by a projekt manager with 'manage' on the phase's projekt" do
      expect(may_edit?(manager_with(:manage, on: phase.projekt), phase_template)).to be true
    end

    it "cannot be changed by a projekt manager with 'manage' on another projekt" do
      expect(may_edit?(manager_with(:manage, on: create(:projekt)), phase_template)).to be false
    end

    it "cannot be changed by a projekt manager with only 'moderate' on the phase's projekt" do
      expect(may_edit?(manager_with(:moderate, on: phase.projekt), phase_template)).to be false
    end
  end

  describe "deficiency report templates" do
    it "can be changed by an administrator and a deficiency report manager" do
      expect(may_edit?(create(:administrator).user, deficiency_report_template)).to be true
      expect(may_edit?(create(:deficiency_report_manager).user, deficiency_report_template)).to be true
    end

    it "cannot be changed by a super projekt manager" do
      expect(may_edit?(create(:projekt_manager, :manage_all).user, deficiency_report_template)).to be false
    end
  end

  it "does not let a citizen change any template" do
    citizen = create(:user)

    expect(may_edit?(citizen, global_template)).to be false
    expect(may_edit?(citizen, phase_template)).to be false
  end
end

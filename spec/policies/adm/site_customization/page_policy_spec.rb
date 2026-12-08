require "rails_helper"

describe Adm::SiteCustomization::PagePolicy do
  let(:projekt) { create(:projekt) }
  let(:projekt_page) { SiteCustomization::Page.new(projekt: projekt) }
  let(:general_page) { SiteCustomization::Page.new }

  def manager_with(permission, on:)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, permission, projekt: on, projekt_manager: manager)
    manager.user
  end

  def may_update?(user, page)
    described_class.new(user, page).update?
  end

  describe "#update?" do
    it "lets an administrator change any page" do
      administrator = create(:administrator).user

      expect(may_update?(administrator, projekt_page)).to be true
      expect(may_update?(administrator, general_page)).to be true
    end

    it "lets a projekt manager with 'manage' change the page of that projekt" do
      expect(may_update?(manager_with(:manage, on: projekt), projekt_page)).to be true
    end

    it "does not let a projekt manager with 'manage' on another projekt change the page" do
      expect(may_update?(manager_with(:manage, on: create(:projekt)), projekt_page)).to be false
    end

    it "does not let a projekt manager with only 'moderate' change the page of that projekt" do
      expect(may_update?(manager_with(:moderate, on: projekt), projekt_page)).to be false
    end

    it "does not let a super projekt manager change a page without a projekt" do
      expect(may_update?(create(:projekt_manager, :manage_all).user, general_page)).to be false
    end

    it "does not let a citizen change any page" do
      expect(may_update?(create(:user), projekt_page)).to be false
    end
  end

  describe "Scope" do
    def resolved_for(user)
      described_class::Scope.new(user, SiteCustomization::Page).resolve
    end

    it "lists all pages for an administrator" do
      expect(resolved_for(create(:administrator).user)).to eq(SiteCustomization::Page)
    end

    it "lists no pages for a super projekt manager" do
      expect(resolved_for(create(:projekt_manager, :manage_all).user)).to be_empty
    end
  end
end

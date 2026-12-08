require "rails_helper"

describe Adm::SiteCustomization::ContentBlockPolicy do
  let(:footer_block) { build(:site_customization_content_block, name: "footer", key: "footer") }
  let(:deficiency_report_footer) do
    build(:site_customization_content_block, key: MailerFooterHelper::DEFICIENCY_REPORT_EMAIL_FOOTER_BLOCK)
  end

  def may_update?(user, block)
    described_class.new(user, block).update?
  end

  it "lets an administrator change any site-wide block" do
    administrator = create(:administrator).user

    expect(may_update?(administrator, footer_block)).to be true
    expect(may_update?(administrator, deficiency_report_footer)).to be true
  end

  it "does not let a super projekt manager change site-wide blocks in /adm" do
    expect(may_update?(create(:projekt_manager, :manage_all).user, footer_block)).to be false
  end

  it "lets a deficiency report manager change the deficiency report email footer only" do
    manager = create(:deficiency_report_manager).user

    expect(may_update?(manager, deficiency_report_footer)).to be true
    expect(may_update?(manager, footer_block)).to be false
  end

  it "does not let a citizen change any block" do
    expect(may_update?(create(:user), footer_block)).to be false
  end

  it "does not let anyone without an account change any block" do
    expect(may_update?(nil, footer_block)).to be false
  end
end

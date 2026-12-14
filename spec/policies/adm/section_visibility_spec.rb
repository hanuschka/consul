require "rails_helper"

describe Adm::SectionVisibility do
  def visible_for(user)
    Adm::SectionVisibility.visible_keys_for(user)
  end

  def switch_budgets(on)
    set_setting("feature.budgets", on ? "true" : nil)
    set_setting("process.budgets", on ? "true" : nil)
  end

  before { switch_budgets(true) }

  it "shows every section to an administrator" do
    allow(Mitmachbox).to receive(:configured?).and_return(true)

    expect(visible_for(create(:administrator).user)).to match_array(Adm::SectionVisibility::SECTION_POLICIES.keys)
  end

  it "hides the Mitmachbox area from an administrator on an instance not connected to it" do
    allow(Mitmachbox).to receive(:configured?).and_return(false)

    expect(visible_for(create(:administrator).user)).not_to include("mitmachbox_instance")
  end

  it "hides valuation from an administrator while budgets are switched off" do
    switch_budgets(false)

    expect(visible_for(create(:administrator).user)).not_to include("valuation")
  end

  it "shows only the projekts section to a projekt manager" do
    expect(visible_for(create(:projekt_manager).user)).to eq(["projekts"])
  end

  it "shows only the projekts section to a super projekt manager" do
    expect(visible_for(create(:projekt_manager, :manage_all).user)).to eq(["projekts"])
  end

  it "shows only the moderation section to a moderator" do
    expect(visible_for(create(:moderator).user)).to eq(["moderation"])
  end

  it "shows only the landing pages section to a landing page manager" do
    expect(visible_for(create(:landing_page_manager).user)).to eq(["landing_pages"])
  end

  it "shows only the deficiency reports section to a deficiency report manager" do
    expect(visible_for(create(:deficiency_report_manager).user)).to eq(["deficiency_reports"])
  end

  it "shows only the deficiency reports section to a deficiency report officer" do
    expect(visible_for(create(:deficiency_report_officer).user)).to eq(["deficiency_reports"])
  end

  it "shows only the municipal plans section to a municipal plan officer" do
    expect(visible_for(create(:municipal_plan_officer).user)).to eq(["municipal_plans"])
  end

  it "shows only the offers section to an offer manager" do
    expect(visible_for(create(:offer_manager).user)).to eq(["offers"])
  end

  it "shows only the ideas section to an idea manager" do
    expect(visible_for(create(:idea_manager).user)).to eq(["ideas"])
  end

  it "shows only the officing section to an officing manager" do
    expect(visible_for(create(:officing_manager).user)).to eq(["officing"])
  end

  it "shows the valuation section to a valuator only while budgets are switched on" do
    valuator = create(:valuator).user

    expect(visible_for(valuator)).to eq(["valuation"])

    switch_budgets(false)

    expect(visible_for(valuator)).to be_empty
  end

  it "shows nothing to a citizen" do
    expect(visible_for(create(:user))).to be_empty
  end
end

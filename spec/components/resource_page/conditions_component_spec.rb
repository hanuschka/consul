require "rails_helper"

describe ResourcePage::ConditionsComponent, type: :component do
  let(:poll) { create(:poll) }
  let(:phase) { poll.projekt_phase }
  let(:keys) { "custom.shared.detail.conditions" }

  before { phase.update!(active: true, start_date: 2.days.ago, end_date: 5.days.from_now) }

  it "names the account and the time even without any restriction" do
    render_inline(described_class.new(resource: poll))

    expect(page).to have_css("section.dt-detail-conditions h2", text: I18n.t("#{keys}.title"))
    expect(page).to have_css("li", text: I18n.t("#{keys}.account"))
    expect(page).to have_css("li", text: I18n.t("#{keys}.period"))
    expect(page).not_to have_css("li", text: I18n.t("#{keys}.place"))
    expect(page).not_to have_css("li", text: I18n.t("#{keys}.age"))
  end

  it "lists the areas, the age and the group a phase is restricted to" do
    phase.update!(geozone_restricted: "only_geozones",
                  age_restriction: create(:age_range, name: "Ab 16 Jahren"))
    phase.geozone_restrictions = [create(:geozone, name: "Altstadt"), create(:geozone, name: "Nordstadt")]
    phase.individual_group_values = [create(:individual_group_value, name: "Bürgerrat")]

    render_inline(described_class.new(resource: poll.reload))

    expect(page).to have_css("li", text: "Altstadt, Nordstadt")
    expect(page).to have_css("li", text: "Ab 16 Jahren")
    expect(page).to have_css("li", text: "Bürgerrat")
    expect(page).to have_css("li i[aria-hidden='true']", count: 5)
  end

  it "names the city where only its citizens take part" do
    phase.update!(geozone_restricted: "only_citizens")

    render_inline(described_class.new(resource: poll))

    expect(page).to have_css("li", text: I18n.t("#{keys}.citizens", city: Setting["org_name"]))
  end

  it "says when guests can take part" do
    phase.update!(user_status: "guest")

    render_inline(described_class.new(resource: poll))

    expect(page).to have_css("li", text: I18n.t("#{keys}.account_guest"))
  end

  it "says first that a poll in test mode deletes its votes when it goes live" do
    poll.update!(live: false)

    render_inline(described_class.new(resource: poll))

    expect(page).to have_css("li:first-child", text: I18n.t("#{keys}.test_mode"))
    expect(page).to have_css("li:first-child", text: I18n.t("#{keys}.test_mode_text"))
    expect(page).to have_css("li:first-child i.fa-flask[aria-hidden='true']")
  end

  it "says nothing about test mode once the poll is live" do
    render_inline(described_class.new(resource: poll))

    expect(page).not_to have_css("li", text: I18n.t("#{keys}.test_mode"))
  end

  it "is left out once the phase has ended" do
    phase.update!(start_date: 10.days.ago, end_date: 2.days.ago)

    render_inline(described_class.new(resource: poll))

    expect(page).not_to have_css(".dt-detail-conditions")
  end

  it "serves the entries of other modules: the conditions of the phase of a proposal" do
    proposal = create(:proposal)
    proposal.projekt_phase.update!(active: true, start_date: 2.days.ago, end_date: 5.days.from_now,
                                   user_status: "verified")

    render_inline(described_class.new(resource: proposal, heading_level: 3))

    expect(page).to have_css("section.dt-detail-conditions h3", text: I18n.t("#{keys}.title"))
    expect(page).to have_css("li", text: I18n.t("#{keys}.account_verified"))
    expect(page).not_to have_css("li", text: I18n.t("#{keys}.test_mode"))
  end

  it "is left out for an entry without a phase" do
    render_inline(described_class.new(resource: create(:deficiency_report)))

    expect(page).not_to have_css(".dt-detail-conditions")
  end
end

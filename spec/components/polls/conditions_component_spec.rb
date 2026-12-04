require "rails_helper"

describe Polls::ConditionsComponent, type: :component do
  let(:poll) { create(:poll) }
  let(:phase) { poll.projekt_phase }

  before { phase.update!(active: true, start_date: 2.days.ago, end_date: 5.days.from_now) }

  it "names the account and the time even without any restriction" do
    render_inline(described_class.new(poll: poll))

    expect(page).to have_css("section.dt-poll-conditions h2", text: I18n.t("custom.polls.detail.conditions.title"))
    expect(page).to have_css("li", text: I18n.t("custom.polls.detail.conditions.account"))
    expect(page).to have_css("li", text: I18n.t("custom.polls.detail.conditions.period"))
    expect(page).not_to have_css("li", text: I18n.t("custom.polls.detail.conditions.place"))
    expect(page).not_to have_css("li", text: I18n.t("custom.polls.detail.conditions.age"))
  end

  it "lists the areas, the age and the group a phase is restricted to" do
    phase.update!(geozone_restricted: "only_geozones",
                  age_restriction: create(:age_range, name: "Ab 16 Jahren"))
    phase.geozone_restrictions = [create(:geozone, name: "Altstadt"), create(:geozone, name: "Nordstadt")]
    phase.individual_group_values = [create(:individual_group_value, name: "Bürgerrat")]

    render_inline(described_class.new(poll: poll.reload))

    expect(page).to have_css("li", text: "Altstadt, Nordstadt")
    expect(page).to have_css("li", text: "Ab 16 Jahren")
    expect(page).to have_css("li", text: "Bürgerrat")
    expect(page).to have_css("li i[aria-hidden='true']", count: 5)
  end

  it "names the city where only its citizens take part" do
    phase.update!(geozone_restricted: "only_citizens")

    render_inline(described_class.new(poll: poll))

    expect(page).to have_css("li", text: I18n.t("custom.polls.detail.conditions.citizens", city: Setting["org_name"]))
  end

  it "says when guests can take part" do
    phase.update!(user_status: "guest")

    render_inline(described_class.new(poll: poll))

    expect(page).to have_css("li", text: I18n.t("custom.polls.detail.conditions.account_guest"))
  end

  it "is left out once the poll has ended" do
    phase.update!(start_date: 10.days.ago, end_date: 2.days.ago)

    render_inline(described_class.new(poll: poll))

    expect(page).not_to have_css(".dt-poll-conditions")
  end
end

require "rails_helper"

describe Polls::GateComponent, type: :component do
  let(:poll) { create(:poll) }
  let(:phase) { poll.projekt_phase }
  let(:keys) { "custom.polls.detail.gate" }

  before { phase.update!(active: true, start_date: 2.days.ago, end_date: 5.days.from_now) }

  def render_for(user, answerable: false)
    render_inline(described_class.new(poll: poll.reload, user: user, answerable: answerable))
  end

  it "is not there for who can answer" do
    render_for(create(:user), answerable: true)

    expect(page).not_to have_css("dialog")
  end

  it "offers a visitor the ways in" do
    render_for(nil)

    expect(page).to have_css("dialog.dt-poll-gate.-sign-in[aria-labelledby='poll-gate-title']")
    expect(page).to have_css("h2#poll-gate-title", text: I18n.t("custom.polls.detail.access.title"))
    expect(page).to have_link(I18n.t("custom.polls.detail.access.sign_in"), href: "/users/sign_in")
    expect(page).to have_link(I18n.t("custom.polls.detail.access.sign_up"), href: "/users/sign_up")
    expect(page).to have_button(I18n.t("#{keys}.close"))
    expect(page).not_to have_css("form")
  end

  it "asks a citizen for the postcode and the date of birth the phase needs" do
    phase.update!(geozone_restricted: "only_geozones", age_restriction: create(:age_range, min_age: 16))
    phase.geozone_restrictions = [create(:geozone, name: "Altstadt")]

    render_for(create(:user))

    expect(page).to have_css("dialog.dt-poll-gate.-data h2", text: I18n.t("#{keys}.title.data"))
    expect(page).to have_css("form.js-poll-gate-form[action='/account/update_missing_data']")
    expect(page).to have_css("input[name='_method'][value='patch']", visible: :all)
    expect(page).to have_css(".dt-poll-gate--fields.-two")
    expect(page).to have_field(I18n.t("#{keys}.data.plz"), type: "text")
    expect(page).to have_field(I18n.t("#{keys}.data.birth"), placeholder: I18n.t("#{keys}.data.birth_placeholder"))
    expect(page).to have_css("input[name='missing_data[birth_date]'][autocomplete='bday'][aria-describedby='poll-gate-birth-format']")
    expect(page).to have_css("#poll-gate-birth-format", text: I18n.t("#{keys}.data.birth_format"))
    expect(page).to have_button(I18n.t("#{keys}.data.save"))
    expect(page).to have_css(".js-poll-gate-errors[role='alert'][hidden]", visible: :all)
    # The sentence of the administration stays, its link does not lead away from the form.
    expect(page).not_to have_css(".dt-poll-gate--text a")
  end

  it "asks only for what the account lacks" do
    phase.update!(geozone_restricted: "only_citizens", age_restriction: create(:age_range, min_age: 16))
    user = create(:user)
    user.update_columns(date_of_birth: 30.years.ago)

    render_for(user)

    expect(page).to have_field(I18n.t("#{keys}.data.plz"))
    expect(page).not_to have_field(I18n.t("#{keys}.data.birth"))
    expect(page).not_to have_css(".dt-poll-gate--fields.-two")
  end

  it "leads to the verification where the phase asks for a verified account" do
    phase.update!(user_status: "verified")

    render_for(create(:user))

    expect(page).to have_css("dialog.dt-poll-gate.-verify h2", text: I18n.t("#{keys}.title.not_verified"))
    expect(page).to have_link(I18n.t("#{keys}.action.not_verified"), href: "/verification")
    expect(page).to have_css(".dt-poll-gate--note", text: I18n.t("#{keys}.back_note"))
    expect(page).not_to have_css("form")
  end

  it "gives the reason where nothing helps" do
    phase.update!(geozone_restricted: "only_geozones")
    phase.geozone_restrictions = [create(:geozone, name: "Altstadt")]
    user = create(:user)
    user.update_columns(plz: 99999)

    render_for(user)

    expect(page).to have_css("dialog.dt-poll-gate.-closed h2", text: I18n.t("#{keys}.title.closed"))
    expect(page).to have_css(".dt-poll-gate--text", text: "Altstadt")
    expect(page).to have_button(I18n.t("#{keys}.close"))
    expect(page).not_to have_css("form")
    expect(page).not_to have_css(".dt-poll-gate--actions a")
  end

  it "leaves the end of a poll to the card of the end" do
    phase.update!(start_date: 9.days.ago, end_date: 2.days.ago)

    render_for(create(:user))

    expect(page).not_to have_css("dialog")
  end
end

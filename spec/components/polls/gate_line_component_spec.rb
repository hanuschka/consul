require "rails_helper"

describe Polls::GateLineComponent, type: :component do
  let(:poll) { create(:poll) }
  let(:phase) { poll.projekt_phase }
  let(:keys) { "custom.polls.detail.gate" }

  before { phase.update!(active: true, start_date: 2.days.ago, end_date: 5.days.from_now) }

  def render_for(user, answerable: false)
    render_inline(described_class.new(poll: poll.reload, user: user, answerable: answerable))
  end

  it "is not there for who can answer" do
    render_for(create(:user), answerable: true)

    expect(page).not_to have_css(".dt-poll-gate-line")
  end

  it "offers a visitor to sign in in the sign-in window or to register, without a window of its own" do
    render_for(nil)

    expect(page).to have_css("p.dt-poll-gate-line", text: I18n.t("#{keys}.line.sign_in"))
    expect(page).to have_css("a.dt-poll-gate-line--action.js-auth-window" \
                             "[href='/users/sign_in?projekt_phase_id=#{phase.id}']",
                             text: I18n.t("custom.polls.detail.access.sign_in"))
    expect(page).to have_css("a.dt-poll-gate-line--action[href='/users/sign_up']:not(.js-auth-window)",
                             text: I18n.t("custom.polls.detail.access.sign_up"))
    expect(page).not_to have_css(".js-poll-gate-open")
  end

  it "names the missing data and opens the window; without scripts the step is the form of the verification" do
    phase.update!(age_restriction: create(:age_range, min_age: 16))

    render_for(create(:user))

    expect(page).to have_css("p.dt-poll-gate-line", text: I18n.t("#{keys}.line.data"))
    expect(page).to have_css("a.js-poll-gate-open[href='/verification'][aria-haspopup='dialog']",
                             text: I18n.t("#{keys}.action.data"))
  end

  it "leads straight to the verification where the phase asks for a verified account" do
    phase.update!(user_status: "verified")

    render_for(create(:user))

    expect(page).to have_css("p.dt-poll-gate-line", text: I18n.t("#{keys}.line.not_verified"))
    expect(page).to have_css("a.dt-poll-gate-line--action[href='/verification']:not(.js-poll-gate-open)",
                             text: I18n.t("#{keys}.action.not_verified"))
  end

  it "gives the reason of the administration where nothing helps, without a step" do
    phase.update!(geozone_restricted: "only_geozones")
    phase.geozone_restrictions = [create(:geozone, name: "Altstadt")]
    user = create(:user)
    user.update_columns(plz: 99999)

    render_for(user)

    expect(page).to have_css("p.dt-poll-gate-line", text: "Altstadt")
    expect(page).not_to have_css(".dt-poll-gate-line--action")
  end
end

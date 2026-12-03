require "rails_helper"

describe "Settings of a point-of-interest phase in /adm", type: :system do
  let(:phase) { create(:point_of_interest_phase) }

  before { login_as(create(:administrator).user) }

  # A long label next to a switch must not squeeze the switch.
  it "shows every switch at the same width, whatever the length of its label" do
    visit general_settings_adm_projekts_phase_path(phase)

    expect(page).to have_css(".toggle-button.small", minimum: 3)
    widths = page.evaluate_script(
      "Array.from(document.querySelectorAll('.toggle-button.small'))" \
      ".map(function(toggle) { return Math.round(toggle.getBoundingClientRect().width); })"
    )

    expect(widths.uniq).to eq [64]
  end
end

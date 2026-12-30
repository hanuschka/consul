require "rails_helper"

# The notes that helpers write tell the link "enter missing data" their phase, so it opens the
# form in the window on the same page (CON-3642). See spec/helpers/links_helper_spec.rb for
# what the link itself decides.
describe "Link to the missing account data in the notes written by helpers", type: :helper do
  let(:user) { create(:user) }
  let(:phase) { create(:proposal_phase, geozone_restricted: "only_citizens") }
  let(:window_link) { %(href="#{missing_data_account_path(projekt_phase_id: phase.id)}") }

  before { allow(helper).to receive(:current_user).and_return(user) }

  it "names the phase in the note of a poll" do
    expect(helper.cannot_answer_callout_text(:missing_user_data, phase)).to include(window_link)
  end

  it "names the phase in the note of a phase" do
    text = helper.projekt_phase_view_permission_problem_message(:missing_user_data, phase)

    expect(text).to include(window_link)
  end

  it "names the phase in the note of a question" do
    text = helper.cannot_answer_projekt_question_callout_text(:missing_user_data, phase)

    expect(text).to include(window_link)
  end

  it "names the phase in the note of a rating on the map" do
    expect(helper.pin_rating_problem_html(:missing_user_data, phase)).to include(window_link)
  end
end

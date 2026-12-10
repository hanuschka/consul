require "rails_helper"

describe Polls::SubNavComponent, type: :component do
  before do
    allow(vc_test_controller).to receive(:current_user).and_return(nil)
  end

  it "is not rendered when the info entry would be its only entry" do
    poll = create(:poll)
    ProjektPhaseSetting
      .find_or_initialize_by(projekt_phase: poll.projekt_phase, key: "feature.resource.report_visible_for_citizens")
      .update!(value: "active")

    render_inline(described_class.new(poll: poll.reload))

    expect(page).not_to have_link(I18n.t("custom.polls.show.info_menu"))
  end
end

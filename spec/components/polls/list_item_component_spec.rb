require "rails_helper"

describe Polls::ListItemComponent, type: :component do
  it "shows the image credit on the poll tile" do
    poll = create(:poll)
    image = poll.build_image(user: create(:user), credits: "©Stadt Rheinfelden (Baden)")
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)

    render_inline(described_class.new(poll: poll.reload))

    expect(page).to have_css(".image-credit-label[title='©Stadt Rheinfelden (Baden)']", count: 1,
                             text: "©Stadt Rheinfelden (Baden)")
    expect(page).to have_css(".image-credit-label .show-for-sr")
  end

  describe "the way into the poll" do
    let(:poll) { create(:poll) }
    let(:phase) { poll.projekt_phase }

    def text(key)
      I18n.t("custom.polls.poll.#{key}")
    end

    before do
      allow(vc_test_controller).to receive(:current_user).and_return(nil)
      phase.update!(active: true, start_date: 2.days.ago, end_date: 5.days.from_now)
    end

    it "is one wide button that asks to take part while the poll runs" do
      render_inline(described_class.new(poll: poll))

      expect(page).to have_css(".resource-item--footer .dt-card-actions a.dt-card-action.-participate" \
                               "[href='/polls/#{poll.id}']", count: 1, text: text("phase_current_button"))
      expect(page).to have_css(".dt-card-action .dt-card-action--label i.fa-arrow-right[aria-hidden='true']")
      expect(page).not_to have_css(".button.-purple")
    end

    it "tells a row when the poll runs, above its button" do
      render_inline(described_class.new(poll: poll))

      days = I18n.t("custom.shared.dates.days_left", count: 5)
      expect(page).to have_css("li.resource-item.-no-row-header .resource-item--header .resource-item--pill",
                               text: days)
      expect(page).to have_css(".resource-item--footer > .resource-item--row-status:first-child " \
                               "p.dt-row-status i.fa-clock[aria-hidden='true']")
      expect(page).to have_css(".resource-item--row-status p.dt-row-status", text: days)
    end

    it "names a past end as a short date in the row and in full on the tile" do
      phase.update!(start_date: 10.days.ago, end_date: 2.days.ago)

      render_inline(described_class.new(poll: poll))

      day = phase.end_date.to_date
      expect(page).to have_css(".resource-item--row-status p.dt-row-status span", exact_text: I18n.t(
        "custom.shared.dates.ends_on", date: I18n.l(day, format: :date_only)
      ))
      expect(page).to have_css(".resource-item--header .resource-item--pill", text: I18n.t(
        "custom.shared.dates.ends_on", date: I18n.l(day, format: :long)
      ))
    end

    it "uses the words the phase gives its button" do
      phase.update!(cta_button_name: "Vote now")

      render_inline(described_class.new(poll: poll))

      expect(page).to have_css("a.dt-card-action.-participate", text: "Vote now")
    end

    it "says so once the visitor has taken part" do
      allow(vc_test_controller).to receive(:current_user).and_return(create(:user))
      allow_any_instance_of(Poll).to receive(:voted_by?).and_return(true)

      render_inline(described_class.new(poll: poll))

      expect(page).to have_css("a.dt-card-action.-done[href='/polls/#{poll.id}']", text: text("participated"))
      expect(page).to have_css(".dt-card-action.-done i.fa-check[aria-hidden='true']")
      expect(page).not_to have_css(".dt-card-action.-participate")
    end

    it "asks a signed-in visitor who has not taken part yet" do
      allow(vc_test_controller).to receive(:current_user).and_return(create(:user))

      render_inline(described_class.new(poll: poll))

      expect(page).to have_css("a.dt-card-action.-participate")
    end

    it "offers the results quietly after the end" do
      phase.update!(start_date: 20.days.ago, end_date: 2.days.ago)

      render_inline(described_class.new(poll: poll))

      expect(page).to have_css("a.dt-card-action.-results", text: text("phase_expired_button"))
      expect(page).to have_css(".dt-card-action.-results i.fa-chart-bar[aria-hidden='true']")
    end

    it "offers a preview quietly before the start" do
      phase.update!(start_date: 3.days.from_now, end_date: 20.days.from_now)

      render_inline(described_class.new(poll: poll))

      expect(page).to have_css("a.dt-card-action.-preview", text: text("phase_not_started_button"))
      expect(page).to have_css(".dt-card-action.-preview i.fa-eye[aria-hidden='true']")
    end
  end
end

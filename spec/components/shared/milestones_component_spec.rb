require "rails_helper"

# The milestones of a phase or of an entry (decided 08.12.2026, galerie/meilensteine): a
# card with the progress, below it the timeline.
describe Shared::MilestonesComponent, type: :component do
  let(:phase) { create(:notification_milestone_phase) }

  def milestone(attributes = {})
    create(:notification_milestone, { milestoneable: phase }.merge(attributes))
  end

  def render_phase
    render_inline(Shared::MilestonesComponent.new(milestones: phase.milestones, milestoneable: phase))
  end

  describe "the timeline" do
    it "is a list with one card per milestone, the date in it" do
      milestone(publication_date: Date.new(2026, 9, 15), description: "The council approved the plan.")
      milestone(publication_date: Date.new(2026, 10, 20), description: "The draft is there.")

      render_phase

      expect(page).to have_css("ol.dt-milestones--list > li.dt-milestone", count: 2)
      expect(page).to have_css("time.dt-milestone--date[datetime='2026-09-15']")
      expect(page).to have_css(".dt-milestone--text", text: "The council approved the plan.")
    end

    it "shows the free text of the date where there is one" do
      milestone(publication_date: Date.new(2026, 9, 15), custom_date: "Autumn 2026")

      render_phase

      expect(page).to have_css("time.dt-milestone--date[datetime='2026-09-15']", text: "Autumn 2026")
    end

    it "names the status as a small label and leaves it out where there is none" do
      status = create(:adm_milestone_status, name: "Approved")
      milestone(status: status)
      milestone(description: "Without a status.")

      render_phase

      expect(page).to have_css(".dt-milestone--status", count: 1, text: "Approved")
      expect(page).not_to have_css(".milestone-item--status")
    end

    it "leaves the text part out for a milestone that has a status only" do
      milestone(status: create(:adm_milestone_status), description: "")

      render_phase

      expect(page).to have_css(".dt-milestone", count: 1)
      expect(page).not_to have_css(".dt-milestone--text")
    end

    it "tells what is planned from what is reached by the date of the backend" do
      milestone(publication_date: Date.current, description: "Reached today.")
      milestone(publication_date: Date.current + 30, custom_date: "Next spring", description: "Opening.")

      render_phase

      expect(page).to have_css(".dt-milestone", count: 2)
      expect(page).to have_css(".dt-milestone.-planned", count: 1)
      expect(page).to have_css(".dt-milestone.-planned .dt-milestone--planned",
                               text: I18n.t("custom.milestones.planned"))
      expect(page).to have_css(".dt-milestone:not(.-planned) .dt-milestone--dot .fa-check")
      expect(page).not_to have_css(".dt-milestone.-planned .dt-milestone--dot .fa-check")
    end

    it "follows the order set in the backend" do
      milestone(publication_date: Date.new(2026, 9, 15), description: "First.")
      milestone(publication_date: Date.new(2026, 10, 20), description: "Second.")

      render_phase
      expect(page.all(".dt-milestone--text").map(&:text).map(&:strip)).to eq ["First.", "Second."]

      setting = phase.settings.find_or_create_by!(key: "feature.general.newest_first")
      setting.update!(value: "active")

      render_phase
      expect(page.all(".dt-milestone--text").map(&:text).map(&:strip)).to eq ["Second.", "First."]
    end
  end

  describe "the progress" do
    it "is a card with the number for the whole and one line per part" do
      create(:adm_progress_bar, progressable: phase, kind: :primary, percentage: 60, title: nil)
      create(:adm_progress_bar, progressable: phase, percentage: 45, title: "Playground")
      milestone

      render_phase

      expect(page).to have_css(".dt-progress h3", text: I18n.t("custom.milestones.progress_title"))
      expect(page).to have_css(".dt-progress--ring[aria-hidden='true']", text: "60")
      expect(page).to have_css(".dt-progress--total", text: "60")
      expect(page).to have_css(".dt-progress--total", text: I18n.t("custom.milestones.progress_total"))
      expect(page).not_to have_css(".dt-progress.-solo")
      expect(page).to have_css(".dt-progress--parts li", count: 1)
      expect(page).to have_css(".dt-progress--parts li", text: "Playground")
      expect(page).to have_css(".dt-progress--parts .dt-progress--value", text: "45")
      expect(page).to have_css("h3.dt-milestones--title:not(.show-for-sr)", text: I18n.t("custom.milestones.title"))
    end

    it "is no stop for the keyboard" do
      create(:adm_progress_bar, progressable: phase, kind: :primary, percentage: 60, title: nil)

      render_phase

      expect(page).not_to have_css(".dt-progress [tabindex]")
    end

    it "is left out without a bar for the whole, the heading of the timeline is for screen readers only" do
      create(:adm_progress_bar, progressable: phase, percentage: 45, title: "Playground")
      milestone

      render_phase

      expect(page).not_to have_css(".dt-progress")
      expect(page).to have_css("h3.dt-milestones--title.show-for-sr")
    end
  end

  it "says so when a phase has nothing to show yet" do
    render_phase

    expect(page).to have_css(".list-empty", text: I18n.t("custom.milestones.empty_title"))
    expect(page).not_to have_css(".dt-milestones")
  end

  describe "on the page of an entry" do
    let(:proposal) { create(:proposal) }

    it "stands in a section that folds, named by its head" do
      create(:notification_milestone, milestoneable: proposal, description: "Checked by the administration.")
      create(:adm_progress_bar, progressable: proposal, kind: :primary, percentage: 30, title: nil)

      render_inline(Shared::MilestonesComponent.new(milestones: proposal.milestones, milestoneable: proposal))

      expect(page).to have_css(".custom-collapse.-opened .custom-collapse--head h3",
                               text: I18n.t("custom.milestones.collapse_title", count: 1))
      expect(page).to have_css(".custom-collapse--body .dt-progress.-solo h4")
      expect(page).not_to have_css(".dt-progress--parts")
      expect(page).to have_css(".custom-collapse--body h4.dt-milestones--title")
      expect(page).to have_css(".custom-collapse--body .dt-milestone", count: 1)
    end

    it "needs no second heading for the timeline without a progress card" do
      create(:notification_milestone, milestoneable: proposal)

      render_inline(Shared::MilestonesComponent.new(milestones: proposal.milestones, milestoneable: proposal))

      expect(page).not_to have_css(".dt-milestones--title")
      expect(page).to have_css("ol.dt-milestones--list[aria-label='#{I18n.t("custom.milestones.title")}']")
    end
  end
end

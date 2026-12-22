require "rails_helper"

# Ideas, deficiency reports and budget investments share the detail page of a proposal: the
# sheet with the image, the line above the title, the author and the text; beside it one card
# with the author, the support and the sharing; on a phone the chip to the comments.
describe "The detail pages of the other modules" do
  def detail_page(path)
    get path

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body).find("main.dt-detail")
  end

  def expect_shared_frame(main, title:)
    expect(main).to have_css("article.dt-detail-sheet h1.dt-detail-title", text: title, count: 1)
    expect(main).to have_css(".dt-detail-sheet .dt-detail-author.-in-side .resource-item--author")
    expect(main).to have_css("aside.sidebar > section.dt-detail-action .dt-detail-who")
    expect(main).not_to have_css(".sidebar-resource-author")
    expect(main).not_to have_css(".resource-page--banner")
  end

  describe "of an idea" do
    let(:idea) { create(:idea, :accepted, title: "A bench in the shade") }

    before { Setting["process.ideas"] = true }

    it "shows the idea on the shared sheet, names the list in the way back and offers support and sharing" do
      main = detail_page(idea_path(idea))

      expect_shared_frame(main, title: "A bench in the shade")
      expect(main).to have_css("a.back.dt-back-link",
                               text: I18n.t("custom.user_resources.sheet.back_to_list", name: I18n.t("ideas.index.title")))
      expect(main).to have_css(".dt-detail-pills .resource-item--pill")
      expect(main).to have_css(".dt-detail-action .dt-detail-support #support_idea_#{idea.id}.supports.-counter")
      expect(main).not_to have_css(".dt-detail-support .dt-support-share")
      expect(main).to have_css(".dt-detail-action .dt-detail-share .social-share-button")
    end

    it "shows the answer of the administration as a band below the image, and no band without one" do
      expect(detail_page(idea_path(idea))).not_to have_css(".dt-detail-answer")

      idea.update!(official_answer: "<p>We will set up two benches in spring.</p>")

      main = detail_page(idea_path(idea))

      expect(main).to have_css(".dt-detail-sheet .dt-detail-hero + .dt-detail-answer + .dt-detail-body")
      expect(main).to have_css(".dt-detail-answer--title", text: I18n.t("custom.shared.detail.official_answer_given"))
      expect(main).to have_css(".dt-detail-answer details:not([open]) summary",
                               text: I18n.t("custom.shared.detail.read_official_answer"))
      expect(main).to have_css(".dt-detail-answer--text", text: "We will set up two benches in spring.", visible: :all)
      expect(main).to have_css(".dt-detail-pills .resource-item--pill")
    end

    it "lets the author delete the idea after asking" do
      login_as(idea.author)

      main = detail_page(idea_path(idea))

      expect(main).to have_css(".dt-detail-own a.dt-detail-row.-danger[data-method='delete']" \
                               "[data-confirm='#{I18n.t("custom.shared.detail.delete_confirmation")}']",
                               text: I18n.t("custom.shared.detail.delete"))
    end
  end

  describe "of a deficiency report" do
    let(:status) { create(:deficiency_report_status, title: "In progress") }
    let(:report) { create(:deficiency_report, admin_accepted: true, title: "A broken bench", status: status) }

    before do
      Setting["process.deficiency_reports"] = true
      Setting["deficiency_reports.allow_voting"] = true
    end

    it "shows the report on the shared sheet with its category above the title and its status as a pill" do
      main = detail_page(deficiency_report_path(report))

      expect_shared_frame(main, title: "A broken bench")
      expect(main).to have_css("div.dt-detail-kicker a[href*='dr_categories=#{report.category.id}']",
                               text: report.category.name)
      expect(main).to have_css(".dt-detail-pills .resource-item--pill", text: "In progress")
      expect(main).to have_css(".dt-detail-support ##{ActionView::RecordIdentifier.dom_id(report)}_votes " \
                               ".supports.-counter.-rating")
      expect(main).to have_css(".dt-detail-action .dt-detail-share .social-share-button")
    end

    it "shows the answer of the administration as a band below the image and keeps the status pill" do
      report.official_answer = "<p>Repaired on Monday.</p>"
      report.save!(validate: false)

      main = detail_page(deficiency_report_path(report))

      expect(main).to have_css(".dt-detail-sheet .dt-detail-hero + .dt-detail-answer")
      expect(main).to have_css(".dt-detail-answer--text", text: "Repaired on Monday.", visible: :all)
      expect(main).to have_css(".dt-detail-pills .resource-item--pill", text: "In progress")
    end

    it "gives the administration its way to the backend in the last card" do
      login_as(create(:administrator).user)

      main = detail_page(deficiency_report_path(report))

      expect(main).to have_css(".dt-detail-admin a.dt-detail-button[href*='/adm/']",
                               text: I18n.t("custom.shared.detail.administer"))
      expect(main).to have_css(".dt-detail-admin .livesubmit-checkbox")
    end
  end

  describe "of a budget investment" do
    let(:investment) { create(:budget_investment, feasibility: "feasible", title: "Trees for the square") }
    let(:budget) { investment.budget }

    before do
      Setting["process.budgets"] = true
      budget.phases.update_all(enabled: true, starts_at: 2.months.from_now, ends_at: 3.months.from_now)
      budget.phases.where(kind: %w[informing accepting reviewing])
            .update_all(starts_at: 2.months.ago, ends_at: 1.month.ago)
      budget.phases.find_by(kind: "selecting").update_columns(starts_at: 1.day.ago, ends_at: 1.month.from_now)
      budget.update_columns(phase: "selecting")
    end

    it "shows the investment on the shared sheet with the support of the card and no tabs" do
      login_as(create(:user))

      main = detail_page(budget_investment_path(budget, investment))

      expect_shared_frame(main, title: "Trees for the square")
      expect(main).to have_css(".dt-detail-support #budget_investment_#{investment.id}_votes .supports.-counter")
      expect(main).to have_css("input[type='hidden'][name='detail'][value='true']", visible: :all)
      expect(main).not_to have_css(".dt-detail-support .dt-support-share")
      expect(main).not_to have_css(".custom-fixed-tabs")
    end
  end
end

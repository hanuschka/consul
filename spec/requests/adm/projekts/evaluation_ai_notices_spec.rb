require "rails_helper"

# What the evaluation page of a phase says about the last AI analysis.
describe "Notices about the AI analysis", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:phase) { create(:proposal_phase, active: true) }
  let(:proposal) { create(:proposal, projekt_phase: phase, title: "Zebrastreifen") }
  let(:scope) { "adm.projekts.projekts.evaluation.ai_notices" }
  let(:notes) { {} }
  let(:ai_stats) do
    { "summary" => "Kurz.", "analysis_notes" => notes,
      "topic_clustering" => [
        { "name" => "Verkehr", "subtopics" => [{ "name" => "Queren", "resource_ids" => [0] }] },
        { "name" => "Nicht zugeordnet", "unassigned" => true,
          "subtopics" => [{ "name" => "Nicht zugeordnet", "resource_ids" => [proposal.id] }] }
      ] }
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    evaluation = phase.projekt.create_projekt_evaluation!(status: :completed, generated_at: Time.current)
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :completed, generated_at: Time.current,
      data: { "phase_id" => phase.id, "phase_title" => "Ideen", "phase_type" => phase.type,
              "stats" => {}, "ai_stats" => ai_stats }
    )
    login_as(admin)
  end

  def page
    get evaluation_phase_adm_projekts_projekt_path(phase.projekt, phase_id: phase.id)
    expect(response).to have_http_status(:ok)
    Capybara.string(response.body)
  end

  it "shows no notice after a complete analysis and lists what is not assigned" do
    html = page

    expect(html).not_to have_css(".kern-alert--warning")
    expect(html).to have_css(".ai-clustering--item-header", text: "Nicht zugeordnet")
    expect(html).to have_css(".ai-clustering--resource-title", text: "Zebrastreifen")
    expect(html.find(".ai-clustering--description").text.squish).to end_with("in 1 Themengruppen")
  end

  it "says that the last analysis failed" do
    phase.update!(ai_stats_refresh_status: :failed)

    expect(page).to have_css("custom-tab-panel[for='ai'] .kern-alert--warning[role='status']",
                             text: I18n.t("#{scope}.refresh_failed_title", locale: :de))
  end

  context "when a grouping failed" do
    let(:notes) { { "failed" => ["topic_clustering"] } }

    it "names it" do
      expect(page).to have_css(".kern-alert--warning", text: "Nicht aktualisiert: Themengruppen.")
    end
  end

  context "when the key findings come from approved themes" do
    let(:themes) do
      %w[Schatten Lärm].map { phase.evaluation_themes.create!(title: it, approved_at: Time.current) }
    end

    before do
      row = phase.projekt_phase_evaluation
      row.update!(data: row.data.merge("key_findings" => [{ "title" => "Es ist zu heiß" }],
                                       "key_findings_themes" => themes.map { it.slice(:id, :title) }))
    end

    it "says nothing while they are approved" do
      expect(page).not_to have_css(".kern-alert--warning")
    end

    it "names the ones that are not approved any more, deleted ones included" do
      themes.first.withdraw_approval!
      expect(page.find(".kern-alert--warning").text.squish)
        .to include("Die „Zentralen Erkenntnisse“ sind nicht mehr aktuell")
        .and include("nicht mehr freigegeben sind: „Schatten“.")

      themes.last.destroy!
      expect(page.find(".kern-alert--warning")).to have_text("„Schatten“ und „Lärm“")

      themes.first.approve!(admin)
      expect(page.find(".kern-alert--warning")).to have_text("freigegeben sind: „Lärm“.")
    end

    it "says nothing when there are no key findings" do
      themes.each(&:withdraw_approval!)
      row = phase.projekt_phase_evaluation
      row.update!(data: row.data.merge("key_findings" => []))

      expect(page).not_to have_css(".kern-alert--warning")
    end

    context "with many themes" do
      let(:themes) { Array.new(7) { |n| phase.evaluation_themes.create!(title: "T#{n + 1}") } }

      it "names five and counts the rest" do
        expect(page.find(".kern-alert--warning")).to have_text("„T5“ und 2 weitere").and have_no_text("T6")
      end
    end
  end

  context "when texts were shortened" do
    let(:notes) do
      { "shortened" => { "count" => 1, "limit" => 4000 },
        "shortened_comments" => { "count" => 12, "limit" => 300 } }
    end

    it "says how many and to which length" do
      alert = page.find(".kern-alert--warning").text.squish

      expect(alert).to include("Von einem Beitrag wurden nur die ersten 4000 Zeichen")
      expect(alert).to include("Von 12 Kommentaren wurden nur jeweils die ersten 300 Zeichen")
    end
  end
end

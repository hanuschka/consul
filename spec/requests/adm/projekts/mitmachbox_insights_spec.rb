require "rails_helper"
require "mitmachbox/error"

# The card „Kernaussagen“ of a Mitmachbox phase on the project's press page: up to
# four figures (value and label) the admin writes by hand and releases. They
# live on the platform as the survey's key figures (insights.headline) and
# make the result board available.
describe "Mitmachbox key figures of a phase", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt) { create(:projekt) }
  let!(:phase) { create(:mitmachbox_phase, projekt: projekt, active: true) }
  let(:survey_id) { phase.mitmachbox_survey_id }

  let(:tab_path) { mitmachbox_insights_section_adm_projekts_phase_path(phase) }
  let(:return_path) { press_adm_projekts_projekt_path(projekt, anchor: "mitmachbox_insights_#{phase.id}") }
  let(:save_path) { mitmachbox_insights_adm_projekts_phase_path(phase) }

  let(:no_insights) { { "insights" => { "status" => "none" } } }
  let(:approved_report) do
    { "insights" => { "status" => "approved", "approved_at" => "2026-11-28T09:15:00Z",
                      "content" => { "headline" => [{ "value" => "412", "label" => "Teilnahmen" },
                                                    { "value" => "73 %", "label" => "wollen mehr Schatten" }],
                                     "findings" => [], "notes" => [],
                                     "unverified" => ["headline.1.value"] } } }
  end
  let(:platform_report) { no_insights }

  let(:reports_resource) do
    instance_double(Mitmachbox::Resources::Reports, find: platform_report, update_insights: approved_report)
  end
  let(:client) { instance_double(Mitmachbox::Client, reports: reports_resource) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def t_ins(key, **options)
    I18n.t("adm.projekts.phases.mitmachbox_insights.#{key}", locale: :de, **options)
  end

  # A stored evaluation row that is still being generated: the tab shows the
  # waiting state, the card reads its figures for the suggestions.
  def create_row(stats)
    evaluation = projekt.create_projekt_evaluation!(status: :processing, generated_at: Time.current)
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :processing, generated_at: Time.current,
      data: { "phase_id" => phase.id, "phase_type" => "ProjektPhase::MitmachboxPhase", "stats" => stats }
    )
  end

  def figure_inputs(body)
    Nokogiri::HTML(body).css("[data-mitmachbox-insights-row]").map do |row|
      [row.at_css("input[name='insights[figures][][value]']")&.[]("value").to_s,
       row.at_css("input[name='insights[figures][][label]']")&.[]("value").to_s]
    end
  end

  describe "the card in its frame on the press page" do
    it "suggests figures from the stored evaluation while none exist" do
      create_row("responses_total" => 412, "places_count" => 3, "days_count" => 9)

      get tab_path

      expect(response).to have_http_status(:ok)
      labels = [t_ins("suggestions.responses", count: 412), t_ins("suggestions.places", count: 3),
                t_ins("suggestions.days", count: 9)].join(", ")
      expect(Capybara.string(response.body)).to have_css(".mitmachbox-insights h3", text: phase.title)
      expect(response.body).to include(ERB::Util.html_escape(t_ins("suggested", labels: labels)))
      expect(figure_inputs(response.body).first(3)).to eq(
        [["412", t_ins("suggestions.responses", count: 412)], ["3", t_ins("suggestions.places", count: 3)],
         ["9", t_ins("suggestions.days", count: 9)]]
      )
    end

    it "is offered on the press page before the press figures and no longer in the evaluation tab" do
      row = create_row("responses_total" => 412, "places_count" => 3, "days_count" => 9)
      row.update!(status: :completed)
      row.projekt_evaluation.update!(status: :completed)
      allow(client).to receive(:results).and_raise(Mitmachbox::ConnectionError, "down")

      get press_adm_projekts_projekt_path(projekt)

      section = Capybara.string(response.body).find("section#press-insights")
      expect(section).to have_css("h2", text: t_ins("title"))
      expect(section).to have_css("p.kern-body--muted", text: t_ins("intro"))
      frame = section.find("turbo-frame#mitmachbox_insights_#{phase.id}")
      expect(frame["src"]).to eq(tab_path)
      expect(frame["loading"]).to eq("lazy")

      get evaluation_adm_projekts_phase_path(phase)

      hint = I18n.t("adm.projekts.phases.evaluation.mitmachbox_intro.insights", locale: :de)
      expect(Capybara.string(response.body)).to have_css(".adm-hint .adm-hint__text", text: hint, visible: :all)
      expect(response.body).not_to include("insights[figures][][value]")
    end

    it "suggests the labels in the singular for a single answer, place or day" do
      create_row("responses_total" => 1, "places_count" => 1, "days_count" => 1)

      get tab_path

      expect(figure_inputs(response.body).first(3))
        .to eq([%w[1 Antwort], %w[1 Erhebungsort], ["1", "Tag mit Antworten"]])
    end

    it "leaves out the places suggestion without places" do
      create_row("responses_total" => 412, "places_count" => 0, "days_count" => 9)

      get tab_path

      expect(figure_inputs(response.body).first(2)).to eq(
        [["412", t_ins("suggestions.responses", count: 412)], ["9", t_ins("suggestions.days", count: 9)]]
      )
      expect(response.body).not_to include(t_ins("suggestions.places", count: 3))
    end

    it "limits the inputs to the platform's lengths and offers four rows at most" do
      get tab_path

      page = Nokogiri::HTML(response.body)
      expect(page.css("input[name='insights[figures][][value]']").map { |input| input["maxlength"] }.uniq).to eq(["10"])
      expect(page.css("input[name='insights[figures][][label]']").map { |input| input["maxlength"] }.uniq).to eq(["70"])
      expect(page.css("[data-mitmachbox-insights-row]").size).to eq(4)
      expect(response.body).to include(t_ins("add"))
    end

    context "with released figures" do
      let(:platform_report) { approved_report }

      it "shows them with the release date, the unverified mark and the withdraw button" do
        get tab_path

        expect(figure_inputs(response.body).first(2)).to eq([["412", "Teilnahmen"], ["73 %", "wollen mehr Schatten"]])
        expect(response.body).to include(t_ins("status_approved", date: "28.11.2026"), t_ins("withdraw"))
        expect(response.body).not_to include(t_ins("suggested", labels: "").split("(").first)

        rows = Nokogiri::HTML(response.body).css("[data-mitmachbox-insights-row]")
        expect(rows[0].text).not_to include(t_ins("unverified"))
        expect(rows[1].text).to include(t_ins("unverified"))
      end

      it "names its fields by phase, so two cards on the press page keep their labels apart" do
        get tab_path

        page = Nokogiri::HTML(response.body)
        inputs = page.css(".mitmachbox-insights input[type=text]")
        expect(inputs.map { |input| input["id"] }).to all(start_with("insights_value_#{phase.id}_")
                                                          .or(start_with("insights_label_#{phase.id}_")))
        inputs.each { |input| expect(page.css("label[for='#{input['id']}']").size).to eq(1) }
      end

      it "offers release and withdraw only, because a plain save would withdraw the release" do
        get tab_path

        buttons = Nokogiri::HTML(response.body).css(".mitmachbox-insights button[name=commit_action]")
        expect(buttons.map { |button| button["value"] }).to eq(%w[approve withdraw])
        expect(buttons.map(&:text).join).to include(t_ins("approve_changes"), t_ins("withdraw"))
        expect(buttons.map(&:text).join).not_to include(t_ins("save"))
      end

      it "ties the unverified mark to its value input and names each remove button by its row" do
        get tab_path

        rows = Nokogiri::HTML(response.body).css("[data-mitmachbox-insights-row]")
        mark = rows[1].at_css("p[id='insights_unverified_#{phase.id}_1']")
        expect(mark.text).to include(t_ins("unverified"))
        expect(rows[1].at_css("#insights_value_#{phase.id}_1")["aria-describedby"])
          .to eq("insights_unverified_#{phase.id}_1")
        expect(rows[0].at_css("#insights_value_#{phase.id}_0")["aria-describedby"]).to be_nil

        labels = rows.map { |row| row.at_css("button[data-action$='remove']")["aria-label"] }
        expect(labels).to eq((1..4).map { |n| "#{t_ins('remove')} (#{n})" })
      end
    end

    context "with a draft" do
      let(:platform_report) do
        { "insights" => { "status" => "draft", "content" => { "headline" => [{ "value" => "5", "label" => "Orte" }] } } }
      end

      it "shows the draft status, the save button and no withdraw button" do
        get tab_path

        expect(response.body).to include(t_ins("status_draft"))
        expect(response.body).not_to include(t_ins("withdraw"))
        buttons = Nokogiri::HTML(response.body).css(".mitmachbox-insights button[name=commit_action]")
        expect(buttons.map { |button| button["value"] }).to eq(%w[approve save])
        expect(figure_inputs(response.body).first).to eq(%w[5 Orte])
      end
    end

    it "escapes the platform's texts" do
      allow(reports_resource).to receive(:find).and_return(
        "insights" => { "status" => "draft", "content" => { "headline" => [{ "value" => "1", "label" => "<b>x</b>" }] } }
      )

      get tab_path

      expect(response.body).not_to include("<b>x</b>")
    end

    it "tolerates hostile shapes from the platform" do
      allow(reports_resource).to receive(:find).and_return(
        "insights" => { "status" => "approved", "approved_at" => ["x"],
                        "content" => { "headline" => ["text", { "value" => { "a" => 1 } }], "unverified" => "headline.0" } }
      )

      get tab_path

      expect(response).to have_http_status(:ok)
    end

    it "keeps the tab working when the platform is down" do
      allow(reports_resource).to receive(:find).and_raise(Mitmachbox::ConnectionError.new("timeout"))

      get tab_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(t_ins("unreachable"))
      expect(response.body).not_to include("insights[figures][][value]")
    end

    it "is not shown without a survey on the platform" do
      phase.update_column(:mitmachbox_survey_id, nil)

      get tab_path

      expect(response.body).not_to include("mitmachbox-insights")
      expect(reports_resource).not_to have_received(:find)
    end
  end

  describe "saving" do
    let(:two_rows) do
      [{ value: "412", label: "Teilnahmen" }, { value: "73 %", label: "wollen mehr Schatten" },
       { value: "", label: "" }, { value: " ", label: " " }]
    end
    let(:two_figures) do
      [{ "value" => "412", "label" => "Teilnahmen" }, { "value" => "73 %", "label" => "wollen mehr Schatten" }]
    end

    it "releases the filled rows" do
      patch save_path, params: { insights: { figures: two_rows }, commit_action: "approve" }

      expect(reports_resource).to have_received(:update_insights).with(survey_id, headline: two_figures, approve: true)
      expect(response).to redirect_to(return_path)
      expect(flash[:notice]).to eq(t_ins("approved"))
    end

    it "saves a draft" do
      patch save_path, params: { insights: { figures: two_rows }, commit_action: "save" }

      expect(reports_resource).to have_received(:update_insights).with(survey_id, headline: two_figures, approve: false)
      expect(flash[:notice]).to eq(t_ins("saved"))
    end

    it "withdraws the release and keeps the figures" do
      patch save_path, params: { insights: { figures: two_rows }, commit_action: "withdraw" }

      expect(reports_resource).to have_received(:update_insights).with(survey_id, headline: two_figures, approve: false)
      expect(flash[:notice]).to eq(t_ins("saved"))
    end

    it "sends the first four rows only" do
      rows = (1..6).map { |n| { value: n.to_s, label: "Zahl #{n}" } }

      patch save_path, params: { insights: { figures: rows }, commit_action: "approve" }

      expect(reports_resource).to have_received(:update_insights) do |_id, headline:, approve:|
        expect(headline.map { |figure| figure["value"] }).to eq(%w[1 2 3 4])
        expect(approve).to be(true)
      end
    end

    it "keeps a row with only a value or only a label" do
      patch save_path, params: { insights: { figures: [{ value: "9", label: "" }, { value: "", label: "Tage" }] },
                                 commit_action: "save" }

      expect(reports_resource).to have_received(:update_insights).with(
        survey_id, headline: [{ "value" => "9", "label" => "" }, { "value" => "", "label" => "Tage" }], approve: false
      )
    end

    it "cuts texts to the platform's lengths" do
      patch save_path, params: { insights: { figures: [{ value: "1234567890123", label: "x" * 80 }] },
                                 commit_action: "save" }

      expect(reports_resource).to have_received(:update_insights).with(
        survey_id, headline: [{ "value" => "1234567890", "label" => "x" * 70 }], approve: false
      )
    end

    it "refuses empty figures without calling the platform" do
      patch save_path, params: { insights: { figures: [{ value: "", label: "" }] }, commit_action: "approve" }

      expect(reports_resource).not_to have_received(:update_insights)
      expect(response).to redirect_to(return_path)
      expect(flash[:alert]).to eq(t_ins("empty"))
    end

    it "refuses a request without figures or with a hostile shape" do
      patch save_path, params: { commit_action: "approve" }
      expect(flash[:alert]).to eq(t_ins("empty"))

      patch save_path, params: { insights: { figures: "x" }, commit_action: "approve" }
      expect(flash[:alert]).to eq(t_ins("empty"))

      patch save_path, params: { insights: "x", commit_action: "approve" }
      expect(response).to redirect_to(return_path)
      expect(flash[:alert]).to eq(t_ins("empty"))

      expect(reports_resource).not_to have_received(:update_insights)
    end

    it "maps a platform refusal" do
      allow(reports_resource).to receive(:update_insights).and_raise(
        Mitmachbox::ForbiddenError.new("Forbidden", http_status: 403, api_code: "foreign_project")
      )

      patch save_path, params: { insights: { figures: two_rows }, commit_action: "approve" }

      expect(response).to redirect_to(return_path)
      expect(flash[:alert]).to be_present
      expect(flash[:alert]).not_to eq("Forbidden")
    end
  end

  describe "rights" do
    let(:manager) { create(:projekt_manager) }

    before do
      create(:projekt_manager_assignment, :moderate, projekt: projekt, projekt_manager: manager)
      login_as(manager.user)
    end

    it "neither shows the card nor saves without the right to update the phase" do
      get tab_path
      expect(response).to have_http_status(:redirect)
      expect(reports_resource).not_to have_received(:find)

      patch save_path, params: { insights: { figures: [{ value: "1", label: "x" }] }, commit_action: "approve" }
      expect(response).to have_http_status(:found)
      expect(response).not_to redirect_to(return_path)
      expect(flash[:alert]).to be_present

      expect(reports_resource).not_to have_received(:update_insights)
    end
  end
end

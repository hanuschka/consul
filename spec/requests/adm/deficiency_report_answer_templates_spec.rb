require "rails_helper"

describe "Answer templates in /adm", type: :request do
  let(:officer) { create(:deficiency_report_officer) }
  let(:report) { create(:deficiency_report) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    report.update!(responsible: officer)
    login_as(officer.user)
  end

  def template(title, text: "Wird bearbeitet.")
    DeficiencyReport::OfficialAnswerTemplate.create!(title: title, text: text)
  end

  def listed_titles
    get adm_deficiency_reports_official_answer_templates_path

    Nokogiri::HTML(response.body).css("tbody th[scope='row']").map { |cell| cell.text.strip }
  end

  def offered_titles
    get adm_deficiency_reports_deficiency_report_path(report)

    Nokogiri::HTML(response.body)
            .css("select[data-editor-id='official_answer_editor_official_answer'] option")
            .map { |option| option.text.strip }.drop(1)
  end

  describe "order" do
    let!(:zaun) { template("Zaun") }

    before do
      template("ampel")
      template("Äste")
    end

    it "lists the templates from A to Z by title, whatever their case and umlauts" do
      expect(listed_titles).to eq %w[ampel Äste Zaun]
    end

    it "offers them in the same order when writing an answer" do
      expect(offered_titles).to eq %w[ampel Äste Zaun]
    end

    it "moves a renamed template to its alphabetical place in both views" do
      patch adm_deficiency_reports_official_answer_template_path(zaun),
            params: { deficiency_report_official_answer_template: { title: "Anker" }}

      expect(listed_titles).to eq %w[ampel Anker Äste]
      expect(offered_titles).to eq %w[ampel Anker Äste]
    end

    it "puts a new template at its alphabetical place in both views" do
      post adm_deficiency_reports_official_answer_templates_path,
           params: { deficiency_report_official_answer_template: { title: "Bank", text: "Wird ersetzt." }}

      expect(listed_titles).to eq %w[ampel Äste Bank Zaun]
      expect(offered_titles).to eq %w[ampel Äste Bank Zaun]
    end
  end

  it "lets the template text wrap, so the actions stay in view" do
    template("Weitergeleitet", text: "<p>Wir haben Ihr Anliegen weitergeleitet.</p>")

    get adm_deficiency_reports_official_answer_templates_path

    row = Nokogiri::HTML(response.body).at_css("tbody tr")
    expect(row.at_css("td")["class"]).to include("adm-table-cell--wrap")
    expect(row.at_css("td").text.strip).to eq "Wir haben Ihr Anliegen weitergeleitet."
  end
end

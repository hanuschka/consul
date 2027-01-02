require "rails_helper"

# The export of the individual answers of a poll, on request with the value
# each respondent has in one address grouping (e.g. a zone).
describe "Adm export of the individual answers of a poll", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt) { create(:projekt) }
  let(:projekt_phase) { create(:voting_phase, projekt: projekt, active: true) }
  let(:question) { create(:poll_question, poll: projekt_phase.poll, title: "Wohnort") }
  let(:option) { create(:poll_question_answer, question: question, title: "Stadt") }
  let(:default_headers) { ["Teilnehmer", "Frage", "Antwort", "Offene Antwort", "Gewicht", "Abgegeben am"] }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)

    resident = create(:user, registered_address: create(:registered_address, groupings: { "Zone" => "3" }))
    question.answers.create!(author: resident, question_answer: option)
  end

  def rows
    CSV.parse(response.body, col_sep: ";", headers: true)
  end

  def page
    Capybara.string(response.body)
  end

  def download_path(**params)
    poll_questions_adm_projekts_phase_path(projekt_phase, format: :csv, **params)
  end

  describe "the download" do
    before { login_as(admin) }

    it "has the column of the chosen address grouping" do
      RegisteredAddress::Grouping.create!(key: "Zone")

      get download_path(address_grouping: "Zone")

      expect(response).to have_http_status(:ok)
      expect(rows.headers.first(3)).to eq %w[Teilnehmer Zone Frage]
      expect(rows.first["Zone"]).to eq "3"
    end

    it "has no address column without a chosen grouping" do
      RegisteredAddress::Grouping.create!(key: "Zone")

      get download_path

      expect(response).to have_http_status(:ok)
      expect(rows.headers).to eq default_headers
    end

    it "has no address column for a key that is not an address grouping" do
      get download_path(address_grouping: "Zone")

      expect(response).to have_http_status(:ok)
      expect(rows.headers).to eq default_headers
    end
  end

  it "is refused to a user who may not change the phase" do
    RegisteredAddress::Grouping.create!(key: "Zone")
    login_as(create(:user))

    get download_path(address_grouping: "Zone")

    expect(response).not_to have_http_status(:ok)
    expect(response.body).not_to include "Teilnehmer"
  end

  describe "the export menu in the evaluation of the phase" do
    let(:menu) do
      title = I18n.t("adm.projekts.phases.poll_questions.download_individual_answers_with_address_grouping",
                     locale: :de)

      "dropdown-select-menu[title='#{title}']"
    end

    before do
      allow(Mitmachbox).to receive(:configured?).and_return(false)

      projekt.create_projekt_evaluation!(status: :completed, generated_at: Time.current)
        .projekt_phase_evaluations.create!(
          projekt_phase: projekt_phase, status: :completed, generated_at: Time.current,
          data: { "phase_id" => projekt_phase.id, "phase_title" => "Umfrage",
                  "phase_type" => projekt_phase.type, "regular_generated_at" => Time.current.iso8601,
                  "stats" => {}}
        )

      login_as(admin)
    end

    it "offers every address grouping as a download of its own" do
      RegisteredAddress::Grouping.create!(key: "Zone", name: "Parkzone")
      RegisteredAddress::Grouping.create!(key: "Bezirk")

      get evaluation_adm_projekts_phase_path(projekt_phase)

      expect(response).to have_http_status(:ok)
      expect(page).to have_css("#{menu} a[href='#{download_path(address_grouping: "Zone")}']",
                               text: "Parkzone")
      expect(page).to have_css("#{menu} a[href='#{download_path(address_grouping: "Bezirk")}']",
                               text: "Bezirk")
    end

    it "is not there on a platform without address groupings" do
      get evaluation_adm_projekts_phase_path(projekt_phase)

      expect(response).to have_http_status(:ok)
      expect(page).to have_css("a[href='#{download_path}']")
      expect(page).not_to have_css(menu)
    end
  end
end

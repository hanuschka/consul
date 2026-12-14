require "rails_helper"

describe "The cross tab picker of a Mitmachbox phase", type: :system do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt) { create(:projekt) }
  let!(:phase) { create(:mitmachbox_phase, projekt: projekt, active: true) }

  def choice_question(id, prompt)
    { "id" => id, "position" => id, "prompt" => prompt, "question_type" => "single_choice", "required" => false,
      "answered" => 40, "reached" => 40, "open_answer_count" => 0,
      "options" => [{ "id" => (id * 10) + 1, "position" => 1, "label" => "Ja", "open_answer" => false, "count" => 40,
                      "count_by_source" => { "device" => 30, "web" => 10 } }] }
  end

  let(:results) do
    { "version" => { "id" => 5, "version_number" => 1, "published_at" => "2026-11-20T08:00:00Z", "languages" => [] },
      "responses_total" => 40, "responses_total_by_source" => { "device" => 30, "web" => 10 },
      "first_captured_at" => "2026-11-14T09:30:00Z", "last_captured_at" => "2026-11-27T13:10:00Z",
      "daily" => { "from" => "2026-11-14", "to" => "2026-11-27", "counts" => [0] * 13 + [40] },
      "hourly" => [], "channels" => [{ "source" => "device", "location" => "Rathaus", "count" => 30 }],
      "languages" => [{ "language" => "de", "count" => 40 }],
      "questions" => [choice_question(11, "Was wünschen Sie sich?"), choice_question(12, "Wie alt sind Sie?")] }
  end
  let(:report) do
    { "hourly" => { "time_zone" => "Europe/Berlin", "channels" => [] }, "crosstabs" => [],
      "settings" => { "pinned_crosstabs" => [], "max_pinned" => 12 },
      "questions" => [{ "id" => 11, "lineage_key" => "q-1", "demographic" => false },
                      { "id" => 12, "lineage_key" => "q-2", "demographic" => true }] }
  end
  let(:client) do
    instance_double(Mitmachbox::Client,
                    results: instance_double(Mitmachbox::Resources::Results, find: results),
                    reports: instance_double(Mitmachbox::Resources::Reports, find: report))
  end

  before do
    evaluation = projekt.create_projekt_evaluation!(status: :completed, generated_at: Time.current)
    evaluation.projekt_phase_evaluations.create!(
      projekt_phase: phase, status: :completed, generated_at: Time.current,
      data: { "phase_id" => phase.id, "phase_title" => "Runde 1", "phase_type" => "ProjektPhase::MitmachboxPhase",
              "regular_generated_at" => Time.current.iso8601,
              "stats" => { "linked" => true, "published" => true, "survey_id" => phase.mitmachbox_survey_id,
                           "responses_total" => 40, "results" => results, "report" => report } }
    )
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
    visit evaluation_phase_adm_projekts_projekt_path(projekt, phase_id: phase.id)
  end

  it "never offers the chosen question as the feature to split it by" do
    expect(page).to have_select "aufgeteilt nach", options: ["Erhebungsort", "Wie alt sind Sie?"]

    select "Wie alt sind Sie?", from: "Frage"

    expect(page).to have_select "aufgeteilt nach", options: ["Erhebungsort", "Was wünschen Sie sich?"]
  end

  it "moves the feature away when the question becomes the same" do
    select "Wie alt sind Sie?", from: "aufgeteilt nach"
    select "Wie alt sind Sie?", from: "Frage"

    expect(page).to have_select "aufgeteilt nach", selected: "Erhebungsort"

    select "Was wünschen Sie sich?", from: "aufgeteilt nach"
    select "Was wünschen Sie sich?", from: "Frage"

    expect(page).to have_select "aufgeteilt nach", selected: "Erhebungsort"
  end
end

require "rails_helper"

describe "Choosing the duplicate protection of a Mitmachbox phase", type: :system do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:survey) do
    { "id" => 7, "title" => "Umfrage", "state" => "draft", "responses_count" => 0,
      "box_participation" => false, "current_version_id" => nil,
      "project" => { "id" => 3, "duplicate_protection" => "open", "count_unconfirmed" => false,
                     "duplicate_protection_locked" => false } }
  end
  let(:client) do
    instance_double(Mitmachbox::Client,
                    surveys: instance_double(Mitmachbox::Resources::Surveys, find: survey))
  end

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
    visit mitmachbox_settings_adm_projekts_phase_path(projekt_phase)
  end

  it "shows the stage and the counting only for the levels they belong to" do
    expect(page).not_to have_field("Registrierte Konten")
    expect(page).not_to have_field("Unbestätigte Antworten mitzählen")

    choose "Bestätigung", allow_label_click: true

    expect(page).to have_field("Registrierte Konten", checked: true)
    expect(page).to have_field("Unbestätigte Antworten mitzählen")

    choose "Teilnahmecodes", allow_label_click: true

    expect(page).not_to have_field("Registrierte Konten")
    expect(page).to have_field("Unbestätigte Antworten mitzählen")

    choose "Offen", allow_label_click: true

    expect(page).not_to have_field("Unbestätigte Antworten mitzählen")
  end
end

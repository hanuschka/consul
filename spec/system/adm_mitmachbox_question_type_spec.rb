require "rails_helper"

describe "Mitmachbox question type in the question form", type: :system do
  let(:admin) { create(:administrator).user }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:questions) do
    [
      { "id" => 1, "position" => 1, "prompt" => "Nutzen Sie die Bibliothek?",
        "question_type" => "single_choice", "required" => false,
        "options" => [{ "id" => 11, "label" => "Ja", "position" => 1 }] }
    ]
  end
  let(:survey) do
    { "id" => 7, "title" => "Umfrage", "state" => "draft", "responses_count" => 0,
      "draft_version" => { "id" => 30, "version_number" => 1 }, "current_version" => nil,
      "current_version_id" => nil }
  end
  let(:client) do
    instance_double(Mitmachbox::Client,
                    surveys: instance_double(Mitmachbox::Resources::Surveys, find: survey),
                    versions: instance_double(Mitmachbox::Resources::Versions,
                                              find: { "id" => 30, "questions" => questions }))
  end
  let(:random_options) { "input[type=checkbox][name='question[random_options]']" }

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  it "hides random answers as soon as the type turns into a rating, and unticks them" do
    visit new_adm_projekts_phase_mitmachbox_question_path(projekt_phase)
    find(random_options).check

    select I18n.t("adm.projekts.mitmachbox.questions.question_types.rating"), from: "question[question_type]"

    expect(page).not_to have_css(random_options)
    expect(find(random_options, visible: :all)).not_to be_checked

    select I18n.t("adm.projekts.mitmachbox.questions.question_types.single_choice"), from: "question[question_type]"

    expect(page).to have_css(random_options)
  end
end

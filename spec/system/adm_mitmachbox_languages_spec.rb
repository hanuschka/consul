require "rails_helper"

describe "Changing the languages of a Mitmachbox survey", type: :system do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:survey) do
    { "id" => 7, "title" => "Umfrage", "state" => "draft", "responses_count" => 0,
      "draft_version" => { "id" => 30, "version_number" => 1 }, "current_version" => nil }
  end
  let(:detail) do
    { "id" => 30, "version_number" => 1, "languages" => %w[ls en], "questions" => [],
      "language_names" => { "de" => "Deutsch", "ls" => "Leichte Sprache", "en" => "Englisch" },
      "available_languages" => [{ "code" => "ls", "name" => "Leichte Sprache" },
                                { "code" => "en", "name" => "Englisch" },
                                { "code" => "tr", "name" => "Türkisch" },
                                { "code" => "uk", "name" => "Ukrainisch" },
                                { "code" => "ru", "name" => "Russisch" }],
      "translation_status" => {} }
  end
  let(:versions) { instance_double(Mitmachbox::Resources::Versions, find: detail, update_languages: {}) }
  let(:client) do
    surveys = instance_double(Mitmachbox::Resources::Surveys, find: survey)
    instance_double(Mitmachbox::Client, versions: versions, surveys: surveys)
  end

  before do
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    allow(Mitmachbox::PublicSurveyService).to receive(:expire!)
    login_as(admin)
    visit edit_languages_adm_projekts_phase_mitmachbox_translations_path(projekt_phase)
  end

  def t_lang(key, **options)
    I18n.t("adm.projekts.mitmachbox.languages.#{key}", locale: :de, **options)
  end

  def chosen
    all("[data-adm--mitmachbox-languages-target='chosen'] tr").map do |row|
      [row.find(".mmb-language-key").text, row["data-code"]]
    end
  end

  it "orders, adds and removes languages on the page and saves them in key order" do
    click_button t_lang("move_down", language: "Leichte Sprache")

    expect(chosen).to eq([%w[2 en], %w[3 ls]])
    expect(page).to have_css("[role=status]", text: t_lang("moved", language: "Leichte Sprache", key: 3))
    expect(page).to have_button(t_lang("move_up", language: "Leichte Sprache"), disabled: false)
    expect(page).to have_button(t_lang("move_down", language: "Leichte Sprache"), disabled: true)

    click_button t_lang("add", language: "Ukrainisch")
    click_button t_lang("add", language: "Türkisch")

    expect(chosen).to eq([%w[2 en], %w[3 ls], %w[4 uk], %w[5 tr]])
    expect(page).to have_button(t_lang("add", language: "Russisch"), disabled: true)
    expect(page).to have_text(t_lang("full"))

    click_button t_lang("remove", language: "Englisch")

    expect(chosen).to eq([%w[2 ls], %w[3 uk], %w[4 tr]])
    expect(page).to have_button(t_lang("add", language: "Russisch"), disabled: false)
    expect(page).to have_button(t_lang("add", language: "Englisch"))
    expect(page).not_to have_text(t_lang("full"))

    find("button[type=submit]", text: t_lang("save")).click

    expect(page).to have_current_path(mitmachbox_questions_adm_projekts_phase_path(projekt_phase))
    expect(versions).to have_received(:update_languages).with(7, 30, %w[ls uk tr])
  end

  it "keeps the focus on the moved language" do
    click_button t_lang("move_down", language: "Leichte Sprache")

    expect(page.evaluate_script("document.activeElement.getAttribute('aria-label')"))
      .to eq(t_lang("move_up", language: "Leichte Sprache"))
  end
end

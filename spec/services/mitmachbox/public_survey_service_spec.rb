require "rails_helper"

describe Mitmachbox::PublicSurveyService do
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys) }
  let(:versions) { instance_double(Mitmachbox::Resources::Versions) }
  let(:client) { instance_double(Mitmachbox::Client, surveys: surveys, versions: versions) }

  let(:survey) do
    { "id" => 7, "state" => "open", "current_version" => { "id" => 42, "version_number" => 3 },
      "project" => { "id" => 3, "duplicate_protection" => "codes", "count_unconfirmed" => false }}
  end
  let(:version_detail) do
    {
      "questions" => [
        { "id" => 2, "position" => 2, "prompt" => "Second", "options" => [] },
        { "id" => 1, "position" => 1, "prompt" => "First",
          "options" => [
            { "id" => 20, "position" => 2, "label" => "B" },
            { "id" => 10, "position" => 1, "label" => "A" }
          ] }
      ]
    }
  end

  before do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    allow(surveys).to receive(:find).with(projekt_phase.mitmachbox_survey_id).and_return(survey)
    allow(versions).to receive(:find).with(7, 42).and_return(version_detail)
  end

  it "resolves the current published version with questions and options in order" do
    result = Mitmachbox::PublicSurveyService.call(projekt_phase)

    expect(result["state"]).to eq("open")
    expect(result["survey_id"]).to eq(7)
    expect(result["version_id"]).to eq(42)
    expect(result["questions"].map { |question| question["id"] }).to eq([1, 2])
    expect(result["questions"].first["options"].map { |option| option["id"] }).to eq([10, 20])
  end

  it "keeps the duplicate protection and the random order flags" do
    version_detail["questions"][0].merge!("random_position" => true, "random_options" => true)

    result = Mitmachbox::PublicSurveyService.call(projekt_phase)

    expect(result["duplicate_protection"]).to eq("codes")
    second = result["questions"].find { |question| question["id"] == 2 }
    expect(second.slice("random_position", "random_options"))
      .to eq("random_position" => true, "random_options" => true)
  end

  it "passes on the languages, their names and the machine notes" do
    version_detail.merge!(
      "languages" => %w[tr ls],
      "language_names" => { "de" => "Deutsch", "tr" => "Türkçe", "ls" => "Leichte Sprache" },
      "ui_texts" => { "tr" => { "machine_translated" => "Makine çevirisi", "submit" => "Gönder" },
                      "ls" => { "machine_translated" => "" } }
    )
    version_detail["questions"][0]["prompt_i18n"] = { "tr" => { "text" => "Ikinci", "state" => "current" } }

    result = Mitmachbox::PublicSurveyService.call(projekt_phase)

    expect(result["languages"]).to eq(%w[tr ls])
    expect(result["language_names"]).to eq("de" => "Deutsch", "tr" => "Türkçe", "ls" => "Leichte Sprache")
    expect(result["machine_notes"]).to eq("tr" => "Makine çevirisi", "ls" => "")
    expect(result["questions"].last["prompt_i18n"]).to eq("tr" => { "text" => "Ikinci", "state" => "current" })
  end

  it "passes on the box's screen texts per language for the Tafel view" do
    ui_texts = { "de" => { "start" => "Start" }, "tr" => { "start" => "Başla" } }
    version_detail.merge!("languages" => %w[tr], "ui_texts" => ui_texts)

    result = Mitmachbox::PublicSurveyService.call(projekt_phase)

    expect(result["ui_texts"]).to eq(ui_texts)
  end

  it "has no languages for a survey without translations" do
    result = Mitmachbox::PublicSurveyService.call(projekt_phase)

    expect(result["languages"]).to eq([])
    expect(result["language_names"]).to eq({})
    expect(result["machine_notes"]).to eq({})
    expect(result["ui_texts"]).to eq({})
  end

  it "caches the payload so a second call performs no further requests" do
    Mitmachbox::PublicSurveyService.call(projekt_phase)

    expect(surveys).not_to receive(:find)
    expect(versions).not_to receive(:find)
    expect(Mitmachbox::PublicSurveyService.call(projekt_phase)["version_id"]).to eq(42)
  end

  it "serves a fresh payload after the cache is expired" do
    Mitmachbox::PublicSurveyService.call(projekt_phase)
    Mitmachbox::PublicSurveyService.expire!(projekt_phase.mitmachbox_survey_id)

    expect(surveys).to receive(:find).and_return(survey)
    expect(versions).to receive(:find).and_return(version_detail)
    Mitmachbox::PublicSurveyService.call(projekt_phase)
  end

  it "fetches the survey afresh after a minute, so changes on the platform show soon" do
    Mitmachbox::PublicSurveyService.call(projekt_phase)

    travel 61.seconds do
      expect(surveys).to receive(:find).and_return(survey)
      expect(versions).to receive(:find).and_return(version_detail)
      Mitmachbox::PublicSurveyService.call(projekt_phase)
    end
  end

  it "returns nil when the survey has no published version" do
    allow(surveys).to receive(:find).and_return(survey.merge("current_version" => nil))

    expect(Mitmachbox::PublicSurveyService.call(projekt_phase)).to be_nil
  end

  it "returns nil and does not raise when the platform errors" do
    allow(surveys).to receive(:find).and_raise(Mitmachbox::Error, "boom")

    expect(Mitmachbox::PublicSurveyService.call(projekt_phase)).to be_nil
  end

  it "asks the platform with short timeouts, so a hanging platform does not hold the page" do
    Mitmachbox::PublicSurveyService.call(projekt_phase)

    expect(Mitmachbox::Client).to have_received(:new).with(open_timeout: 2, read_timeout: 5)
  end

  it "remembers a failed lookup for a minute instead of asking again on every page view" do
    allow(surveys).to receive(:find).and_raise(Mitmachbox::ConnectionError, "timeout")
    2.times { expect(Mitmachbox::PublicSurveyService.call(projekt_phase)).to be_nil }
    expect(surveys).to have_received(:find).once

    allow(surveys).to receive(:find).and_return(survey)
    travel 61.seconds do
      expect(Mitmachbox::PublicSurveyService.call(projekt_phase)["version_id"]).to eq(42)
    end
  end

  it "forgets a failed lookup once the survey is expired" do
    allow(surveys).to receive(:find).and_raise(Mitmachbox::ConnectionError, "timeout")
    Mitmachbox::PublicSurveyService.call(projekt_phase)

    allow(surveys).to receive(:find).and_return(survey)
    Mitmachbox::PublicSurveyService.expire!(projekt_phase.mitmachbox_survey_id)
    expect(Mitmachbox::PublicSurveyService.call(projekt_phase)["version_id"]).to eq(42)
  end

  it "returns nil when the phase has no remote survey" do
    projekt_phase.update_columns(mitmachbox_survey_id: nil)

    expect(Mitmachbox::PublicSurveyService.call(projekt_phase)).to be_nil
  end

  it "returns nil when the integration is not configured" do
    allow(Mitmachbox).to receive(:configured?).and_return(false)

    expect(Mitmachbox::PublicSurveyService.call(projekt_phase)).to be_nil
  end
end

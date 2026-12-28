require "rails_helper"

describe Mitmachbox::PublicTafelService do
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:survey) { { "id" => 7, "project" => { "id" => 3 }} }
  let(:project) do
    { "id" => 3, "tafel_source" => "design", "design" => { "style" => "klar" },
      "updated_at" => "2026-12-01T10:00:00Z" }
  end
  let(:plate) { { "source" => "design", "updated_at" => "2026-11-20T09:00:00Z" } }

  let(:surveys) { instance_double(Mitmachbox::Resources::Surveys, find: survey) }
  let(:projects) { instance_double(Mitmachbox::Resources::Projects, find: project) }
  let(:dauertafel) { instance_double(Mitmachbox::Resources::Dauertafel, find: plate) }
  let(:client) do
    instance_double(Mitmachbox::Client, surveys: surveys, projects: projects, dauertafel: dauertafel)
  end

  before do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
  end

  def tafel
    Mitmachbox::PublicTafelService.call(projekt_phase)
  end

  it "names a designed board as one picture with its print bleed" do
    expect(tafel["project_id"]).to eq(3)
    expect(tafel["layers"]).to eq([{ "name" => "tafel", "bleed" => true }])
    expect(tafel["geometry"]).to eq(Mitmachbox::PublicTafelService::GEOMETRY)
    expect(dauertafel).not_to have_received(:find)
  end

  it "asks the platform with short timeouts, so the picture's request never hangs for long" do
    tafel

    expect(Mitmachbox::Client).to have_received(:new).with(open_timeout: 2, read_timeout: 5)
  end

  it "shows an uploaded board as it is" do
    project.merge!("tafel_source" => "upload", "tafel_upload" => { "filename" => "tafel.pdf" })

    expect(tafel["layers"]).to eq([{ "name" => "tafel", "bleed" => false }])
  end

  it "lays the foil of a foil project on the organisation's plate" do
    project.merge!("tafel_source" => "foil", "foil_source" => "design")

    expect(tafel["layers"])
      .to eq([{ "name" => "plate", "bleed" => true }, { "name" => "foil", "bleed" => true }])
  end

  it "takes an uploaded plate and an uploaded foil without bleed" do
    project.merge!("tafel_source" => "foil", "foil_source" => "upload")
    plate["source"] = "upload"

    expect(tafel["layers"])
      .to eq([{ "name" => "plate", "bleed" => false }, { "name" => "foil", "bleed" => false }])
  end

  it "has no picture while the board is not made yet" do
    project.delete("design")
    expect(tafel).to be_nil

    project.merge!("tafel_source" => "upload")
    Rails.cache.clear
    expect(tafel).to be_nil
  end

  it "has no picture for a foil project without a plate" do
    project.merge!("tafel_source" => "foil")
    allow(dauertafel).to receive(:find).and_return(nil)

    expect(tafel).to be_nil
  end

  it "takes the platform's geometry where the project sends one" do
    project["geometry"] = { "bleed" => 5, "field" => { "x" => 30 }}

    expect(tafel["geometry"]).to eq(
      "trim" => { "w" => 420.0, "h" => 594.0 }, "bleed" => 5.0,
      "field" => { "x" => 30.0, "y" => 65.0, "w" => 380.0, "h" => 280.0 }
    )
  end

  it "gets a new version with every change of the board or of the plate" do
    first = tafel["version"]

    Rails.cache.clear
    project["updated_at"] = "2026-12-02T10:00:00Z"
    second = tafel["version"]

    Rails.cache.clear
    project.merge!("tafel_source" => "foil")
    third = tafel["version"]

    Rails.cache.clear
    plate["updated_at"] = "2026-12-03T10:00:00Z"

    expect([first, second, third, tafel["version"]].uniq.size).to eq(4)
  end

  it "asks the platform once a minute, and for the survey's project once an hour" do
    travel_to(Time.zone.local(2026, 12, 10, 12, 0)) { 2.times { tafel } }

    expect(projects).to have_received(:find).once
    expect(surveys).to have_received(:find).once

    travel_to(Time.zone.local(2026, 12, 10, 12, 2)) { tafel }

    expect(projects).to have_received(:find).twice
    expect(surveys).to have_received(:find).once
  end

  it "remembers a failure for a minute instead of asking with every visitor" do
    allow(projects).to receive(:find).and_raise(Mitmachbox::ApiError.new(http_status: 500))

    travel_to(Time.zone.local(2026, 12, 10, 12, 0)) do
      expect(tafel).to be_nil
      expect(tafel).to be_nil
    end
    expect(projects).to have_received(:find).once

    travel_to(Time.zone.local(2026, 12, 10, 12, 2)) { tafel }
    expect(projects).to have_received(:find).twice
  end

  it "does not ask the platform where it is not set up or the phase has no survey" do
    allow(Mitmachbox).to receive(:configured?).and_return(false)
    expect(tafel).to be_nil

    allow(Mitmachbox).to receive(:configured?).and_return(true)
    projekt_phase.update_column(:mitmachbox_survey_id, nil)
    expect(tafel).to be_nil

    expect(Mitmachbox::Client).not_to have_received(:new)
  end
end

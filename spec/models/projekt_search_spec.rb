require "rails_helper"

describe Projekt, "search" do
  let(:projekt) { create(:projekt, name: "Stadtteilfest") }

  def found?(terms)
    Projekt.search(terms).include?(projekt)
  end

  it "follows the visible text of the content blocks" do
    content_block = create(
      :site_customization_content_block,
      projekt: projekt,
      body: %(<p class="geheimklasse">Wasserspielplatz</p><p><b>Eis</b>diele</p>)
    )

    expect(projekt.reload.search_text).to include("wasserspielplatz eisdiele")
    expect(found?("Wasserspielplatz")).to be true
    expect(found?("Eisdiele")).to be true
    expect(found?("geheimklasse")).to be false

    content_block.update!(visible: false)
    expect(found?("Wasserspielplatz")).to be false

    content_block.update!(visible: true, body: "<p>Eisdiele</p>")
    expect(found?("Wasserspielplatz")).to be false
    expect(found?("Eisdiele")).to be true

    content_block.destroy!
    expect(found?("Eisdiele")).to be false
  end

  it "finds the new page title and not the old one" do
    projekt.page.update!(title: "Sommerkonzert")

    expect(found?("Sommerkonzert")).to be true
    expect(found?("Stadtteilfest")).to be false

    I18n.with_locale(:de) { projekt.page.update!(title: "Sommerfest") }
    expect(found?("Sommerkonzert")).to be true
  end

  it "finds an AI-generated block once the generation completes" do
    content_block = create(
      :site_customization_content_block,
      projekt: projekt,
      body: "<p>Wasserspielplatz</p>",
      ai_generation_data: { "mode" => "add", "status" => "processing" }
    )

    expect(found?("Wasserspielplatz")).to be false

    SiteCustomization::ContentBlock.unscoped.find(content_block.id).mark_ai_generation_status!("completed")

    expect(found?("Wasserspielplatz")).to be true
  end

  it "finds a copy by the text of its copied blocks" do
    create(:site_customization_content_block, projekt: projekt, body: "<p>Wasserspielplatz</p>")
    copy = create(:projekt, name: "Kopie", activated: false)

    Projekts::CopyService.call(source: projekt, copy: copy)

    expect(Projekt.search("Wasserspielplatz")).to include(copy)
  end

  describe "visibility period" do
    include ActiveJob::TestHelper

    it "reindexes when a block appears and when it disappears" do
      visible_from = Time.zone.local(2026, 12, 10, 9, 30, 40)
      visible_until = Time.zone.local(2026, 12, 11, 18, 15, 10)

      travel_to Time.zone.local(2026, 12, 8, 12, 0) do
        projekt
        create(
          :site_customization_content_block,
          projekt: projekt,
          body: "<p>Wasserspielplatz</p>",
          visible_from: visible_from,
          visible_until: visible_until
        )
      end

      scheduled_times = enqueued_jobs.map { |job| Time.zone.parse(job["scheduled_at"]) }
      expect(scheduled_times).to contain_exactly(
        Time.zone.local(2026, 12, 10, 9, 30),
        Time.zone.local(2026, 12, 11, 18, 16)
      )
      expect(enqueued_jobs.map { |job| job["job_class"] }.uniq).to eq ["Projekts::ReindexSearchJob"]
      expect(found?("Wasserspielplatz")).to be false

      travel_to Time.zone.local(2026, 12, 10, 9, 30) do
        Projekts::ReindexSearchJob.perform_now(projekt.id)
      end
      expect(found?("Wasserspielplatz")).to be true

      travel_to Time.zone.local(2026, 12, 11, 18, 16) do
        Projekts::ReindexSearchJob.perform_now(projekt.id)
      end
      expect(found?("Wasserspielplatz")).to be false
    end
  end
end

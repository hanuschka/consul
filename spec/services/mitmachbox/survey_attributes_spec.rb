require "rails_helper"

describe Mitmachbox::SurveyAttributes do
  let(:projekt) { create(:projekt, name: "Bibliothek") }
  let(:phase) { create(:mitmachbox_phase, projekt: projekt, phase_tab_name: "Umfrage") }
  let(:attributes) { described_class.new(phase) }

  before do
    set_setting("url", "https://beteiligung.example.de")
    projekt.page.update!(slug: "bibliothek")
  end

  describe "#title" do
    it "joins page title, phase title and phase id" do
      expect(attributes.title).to eq "Bibliothek – Umfrage (##{phase.id})"
    end

    it "cuts long page titles to 120 characters in total and keeps the id suffix" do
      projekt.page.update!(title: "a" * 300)

      expect(attributes.title.length).to eq 120
      expect(attributes.title).to end_with " (##{phase.id})"
    end

    it "falls back to the projekt title when there is no page" do
      projekt.page.destroy!
      projekt.reload

      expect(attributes.title).to eq "Bibliothek – Umfrage (##{phase.id})"
    end
  end

  describe "#project" do
    it "sends external id, page title and absolute page url" do
      expect(attributes.project).to eq(
        external_id: projekt.id.to_s,
        title: "Bibliothek",
        url: "https://beteiligung.example.de/bibliothek"
      )
    end

    it "adds the subtitle as plain text description" do
      projekt.page.update!(subtitle: "<p>Mehr <b>lesen</b></p>")

      expect(attributes.project[:description]).to eq "Mehr lesen"
    end

    it "keeps words apart across line breaks and paragraphs" do
      projekt.page.update!(subtitle: "<p>Eins<br>zwei</p><p>drei</p>")

      expect(attributes.project[:description]).to eq "Eins zwei drei"
    end

    it "leaves the description out when the subtitle is blank" do
      projekt.page.update!(subtitle: "<p> </p>")

      expect(attributes.project).not_to have_key(:description)
    end

    it "leaves the url out when the instance url is blank" do
      set_setting("url", "")

      expect(attributes.project).not_to have_key(:url)
    end

    it "leaves the url out when the instance url is relative" do
      set_setting("url", "/relative")

      expect(attributes.project).not_to have_key(:url)
    end

    it "leaves the url out when the instance url is missing" do
      allow(Setting).to receive(:[]).and_call_original
      allow(Setting).to receive(:[]).with("url").and_return(nil)

      expect(attributes.project).not_to have_key(:url)
    end

    it "falls back to the projekt title and sends no url without a page" do
      projekt.page.destroy!
      projekt.reload

      expect(attributes.project).to eq(external_id: projekt.id.to_s, title: "Bibliothek")
    end
  end

  describe "#schedule" do
    it "returns ISO dates and keeps nil as a key" do
      phase.update_columns(start_date: Date.new(2026, 12, 1), end_date: nil)

      expect(attributes.schedule).to eq(starts_on: "2026-12-01", ends_on: nil)
    end
  end

  describe "#to_h" do
    it "bundles title, project and schedule" do
      phase.update_columns(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 31))

      expect(attributes.to_h).to eq(
        title: attributes.title,
        project: attributes.project,
        starts_on: "2026-12-01",
        ends_on: "2026-12-31"
      )
    end

    it "leaves the schedule out with include_schedule: false" do
      phase.update_columns(start_date: Date.new(2026, 12, 1), end_date: Date.new(2026, 12, 31))

      expect(attributes.to_h(include_schedule: false)).to eq(title: attributes.title, project: attributes.project)
    end
  end
end

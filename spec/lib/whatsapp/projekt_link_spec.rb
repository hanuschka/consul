require "rails_helper"

describe Whatsapp::ProjektLink do
  describe ".event_url" do
    let(:projekt_event) { create(:projekt_event, weblink: "https://veranstalter.example.org") }

    it "links to the page of the event, not to the organiser's weblink" do
      url = described_class.event_url(projekt_event)

      expect(url).to end_with "/events/#{projekt_event.id}"
      expect(url).not_to include "veranstalter.example.org"
    end
  end
end

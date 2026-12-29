require "rails_helper"

describe Shared::ProjektLabelsComponent, type: :component do
  let(:proposal) { create(:proposal) }

  def add_labels(*names)
    names.each do |name|
      proposal.projekt_labels << ProjektLabel.create!(projekt_phase: proposal.projekt_phase, name: name,
                                                      icon: "tree")
    end
  end

  it "names every label" do
    add_labels("Parks", "Paths")

    render_inline(Shared::ProjektLabelsComponent.new(resource: proposal.reload))

    expect(page).to have_css(".projekt-label", count: 2)
    expect(page).to have_css(".projekt-label", text: "Parks")
    expect(page).to have_css(".projekt-label", text: "Paths")
    expect(page).not_to have_css(".resource-topic")
  end

  describe "compact, the way the cards ask for it" do
    def render_compact
      render_inline(Shared::ProjektLabelsComponent.new(resource: proposal.reload, compact: true))
    end

    it "names up to two topics as quiet chips" do
      add_labels("Parks", "Paths")

      render_compact

      expect(page).to have_css(".resource-topics .resource-topic", count: 2)
      expect(page).to have_css(".resource-topic i.fa-tree[aria-hidden='true']", count: 2)
      expect(page).to have_css(".resource-topic .resource-topic--name", text: "Parks")
      expect(page).to have_css(".resource-topic .resource-topic--name", text: "Paths")
      expect(page).not_to have_css(".resource-topic.-more")
      expect(page).not_to have_css(".projekt-label")
    end

    it "counts the topics beyond the second and keeps their names" do
      add_labels("Parks", "Paths", "Benches", "Play")

      render_compact

      expect(page).to have_css(".resource-topic", count: 3)
      expect(page).to have_css(".resource-topic.-more[title='Benches, Play'] [aria-hidden='true']", text: "+2")
      expect(page).to have_css(".resource-topic.-more .dt-sr", text: "Benches, Play")
    end

    it "says what the chips are in the words of the phase" do
      proposal.projekt_phase.update!(labels_name: "Areas")
      add_labels("Parks")

      render_compact

      expect(page).to have_css(".resource-topics > .dt-sr", text: "Areas:")
    end

    it "renders nothing without topics" do
      render_compact

      expect(page).not_to have_css(".resource-topics")
    end
  end
end

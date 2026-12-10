require "rails_helper"

describe SiteCustomization::ContentCard do
  def card(kind)
    SiteCustomization::ContentCard.get_or_create_for_homepage.find { |card| card.kind == kind }
  end

  let(:record) { Struct.new(:id) }

  describe "#item_order_supported?" do
    it "holds for the tiles of projects, polls and events" do
      supported = SiteCustomization::ContentCard::KINDS.select { |kind| card(kind).item_order_supported? }

      expect(supported).to match_array(
        %w[active_projekts current_projekts expired_projekts current_polls events]
      )
    end
  end

  describe "#item_order" do
    it "is empty for a card nobody has put in order" do
      expect(card("events").item_order).to eq([])
    end

    it "is stored next to the limits and leaves them alone" do
      content_card = card("events")

      content_card.update!(item_order: ["7", 3, 7, 0, "x"])

      expect(content_card.reload.item_order).to eq([7, 3])
      expect(content_card.settings["limit"]).to eq(3)
    end

    it "survives a change of the limit" do
      content_card = card("events")
      content_card.update!(item_order: [7, 3])

      content_card.update!(limit: 5)

      expect(content_card.reload.item_order).to eq([7, 3])
    end

    it "leaves the settings when the order is given back" do
      content_card = card("events")
      content_card.update!(item_order: [7, 3])

      content_card.update!(item_order: [])

      expect(content_card.reload.settings.to_h).to eq("limit" => 3)
    end

    it "belongs to one card only" do
      card("events").update!(item_order: [7, 3])

      expect(card("current_projekts").item_order).to eq([])
    end
  end

  describe "#in_item_order" do
    let(:records) { [1, 2, 3, 4, 5].map { |id| record.new(id) } }

    it "keeps the given order while there is no manual one" do
      expect(card("events").in_item_order(records).map(&:id)).to eq([1, 2, 3, 4, 5])
    end

    it "puts records the order does not know yet in front, as they came, the hand-ordered ones behind" do
      content_card = card("events")
      content_card.item_order = [5, 2]

      expect(content_card.in_item_order(records).map(&:id)).to eq([1, 3, 4, 5, 2])
    end

    it "ignores ids of records that are no longer there" do
      content_card = card("events")
      content_card.item_order = [9, 4, 8, 1]

      expect(content_card.in_item_order(records).map(&:id)).to eq([2, 3, 5, 4, 1])
    end
  end
end

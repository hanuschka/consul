require "rails_helper"

describe ContentCard::Items do
  def card(kind, landing_page: nil)
    cards =
      if landing_page
        SiteCustomization::ContentCard.get_or_create_for_landing_page(landing_page.id)
      else
        SiteCustomization::ContentCard.get_or_create_for_homepage
      end

    cards.find { |content_card| content_card.kind == kind }
  end

  # The projects of a page are loaded once per request; every reading here is a new request.
  def items(content_card, custom_page: nil)
    Current.reset

    ContentCard::Items.new(content_card, custom_page: custom_page)
  end

  def titles(records)
    records.map(&:title)
  end

  def homepage_event(title, datetime, projekt: create(:projekt))
    phase = ProjektPhase::EventPhase.create!(projekt: projekt, active: true)
    phase.settings.find_or_initialize_by(key: "feature.general.show_on_home_page").update!(value: "active")

    create(:projekt_event, projekt_phase: phase, title: title, datetime: datetime)
  end

  describe "projects" do
    let(:content_card) { card("active_projekts") }
    # The newest project comes first in the tile, so the list reads A to E.
    let!(:projekts) do
      %w[E D C B A].map { |name| create(:projekt, name: name, show_in_homepage: true) }.reverse
    end

    it "come in the tile's own order while nobody has put them in order" do
      expect(titles(items(content_card).to_a)).to eq(%w[A B C D E])
      expect(titles(items(content_card).first(3))).to eq(%w[A B C])
    end

    it "start with the project moved to the top, followed by the next ones up to the limit" do
      content_card.update!(item_order: [projekts.last.id] + projekts.first(4).map(&:id))

      expect(titles(items(content_card).first(3))).to eq(%w[E A B])
    end

    it "put a project that qualifies later in front of the ordered ones" do
      content_card.update!(item_order: projekts.reverse.map(&:id))
      create(:projekt, name: "F", show_in_homepage: true)

      expect(titles(items(content_card).to_a)).to eq(%w[F E D C B A])
      expect(titles(items(content_card).first(3))).to eq(%w[F E D])
    end

    it "drop a project that no longer qualifies without breaking the order of the rest" do
      content_card.update!(item_order: projekts.reverse.map(&:id))
      projekts[3].update!(show_in_homepage: false)

      expect(titles(items(content_card).to_a)).to eq(%w[E C B A])
    end

    it "keep one order per tile" do
      content_card.update!(item_order: [projekts[2].id, projekts[0].id])
      projekts.each { |projekt| projekt.update!(total_duration_end: 1.day.ago, show_in_overview_page: true) }

      expect(titles(items(card("expired_projekts")).to_a)).to eq(%w[A B C D E])
    end

    it "of a landing page follow the order of that page's tile" do
      landing_page = SiteCustomization::Page.create!(title: "Mobil", slug: "mobil", status: "published",
                                                     landing: true)
      own = %w[Y X].map do |name|
        create(:projekt, name: name, show_in_homepage: true, landing_page: landing_page)
      end.reverse
      landing_card = card("active_projekts", landing_page: landing_page)
      landing_card.update!(item_order: own.reverse.map(&:id))

      expect(titles(items(landing_card, custom_page: landing_page).to_a)).to eq(%w[Y X])
      expect(titles(items(content_card).first(2))).to eq(%w[X Y])
    end
  end

  describe "events" do
    let(:content_card) { card("events") }
    let!(:first_event) { homepage_event("First", 1.week.from_now) }
    let!(:third_event) { homepage_event("Third", 3.weeks.from_now) }

    before { homepage_event("Second", 2.weeks.from_now) }

    it "come by date while nobody has put them in order" do
      expect(titles(items(content_card).first(2))).to eq(%w[First Second])
    end

    it "follow the hand-made order, an event it does not know yet comes first" do
      content_card.update!(item_order: [third_event.id, first_event.id])

      expect(titles(items(content_card).to_a)).to eq(%w[Second Third First])
      expect(titles(items(content_card).first(2))).to eq(%w[Second Third])
    end

    it "leave out an event that is over, whatever the order says" do
      content_card.update!(item_order: [third_event.id, first_event.id])
      first_event.update!(datetime: 2.days.ago)

      expect(titles(items(content_card).to_a)).to eq(%w[Second Third])
    end
  end

  describe "polls" do
    let(:content_card) { card("current_polls") }

    def running_poll(name)
      phase = create(:voting_phase, active: true, start_date: 1.week.ago, end_date: 1.week.from_now)
      phase.poll.update!(name: name)
      phase.poll
    end

    it "follow the hand-made order, a poll it does not know yet comes first" do
      polls = %w[Alpha Beta Gamma].map { |name| running_poll(name) }

      expect(titles(items(content_card).to_a)).to eq(%w[Alpha Beta Gamma])

      content_card.update!(item_order: [polls.last.id, polls.first.id])

      expect(titles(items(content_card).to_a)).to eq(%w[Beta Gamma Alpha])
    end
  end

  it "is empty for a tile without entries to put in order" do
    create(:projekt, show_in_homepage: true)

    expect(items(card("latest_resources")).to_a).to eq([])
  end
end

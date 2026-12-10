require "rails_helper"

describe DemoInstance::Seeder do
  let(:content) { DemoInstance.content }

  def use_url(url)
    Setting["url"] = url
    Current.settings = nil
  end

  before do
    allow(Geocoder).to receive(:search).and_return([])
    use_url("https://demo.demokratie.today")
  end

  describe "on any other instance" do
    before { use_url("https://beteiligung.example.org") }

    it "stops before it changes anything" do
      counts = record_counts

      expect { DemoInstance::Seeder.call }.to raise_error(DemoInstance::NotDemoInstance)
      expect(record_counts).to eq counts
    end

    it "stops on a staging server even when forced" do
      allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("staging"))
      counts = record_counts

      expect { DemoInstance::Seeder.call(force: true) }.to raise_error(DemoInstance::NotDemoInstance)
      expect(record_counts).to eq counts
    end
  end

  def record_counts
    [Projekt, ProjektPhase, User, Comment, Proposal, Vote, Poll::Answer, Budget::Investment,
     ProjektEvent, DeficiencyReport, Offer, MunicipalPlan, NavbarItem]
      .index_with { |model| model.unscoped.count }
  end

  it "builds every phase type with running phases, the modules and the top navigation" do
    I18n.with_locale(:de) { create(:projekt, name: "Smart-City-Strategie") }

    result = DemoInstance::Seeder.call

    all_phases = Projekt.find_by!(name: "Neugestaltung Marktplatz")
    phase_types = ProjektPhase::PROJEKT_PHASES_TYPES - ["ProjektPhase::DebatePhase"]
    expect(all_phases.projekt_phases.pluck(:type)).to match_array phase_types
    expect(result[:projekts].size).to eq content["projekts"].size + 1
    expect(ProjektPhase.where(projekt: result[:projekts]).map(&:current?)).to all(be true)

    expect(Projekt.find_by!(name: "Smart-City-Strategie")).to have_attributes(
      show_in_overview_page: false, show_in_navigation: false
    )
    expect(DeficiencyReport.count).to eq content.dig("deficiency_reports", "reports").size
    expect(Offer.count).to eq content.dig("offers", "items").size
    expect(MunicipalPlan.count).to eq content.dig("municipal_plans", "plans").size
    expect(User.find_by!(email: "demo-buerger-1@example.com")).to have_attributes(newsletter: false,
                                                                                  email_digest: false)

    top_level = I18n.with_locale(:de) { NavbarItem.global.top_level.map(&:title) }
    expect(top_level).to eq ["Projekte", "Mängelmelder", "Veranstaltungen", "Angebotslandkarte",
                             "Vorhabenliste", "Mitmachboxen"]
    expect(NavbarItem.global.top_level.first.children.count).to eq content["projekts"].size + 1
    page_block = result[:page].content_blocks.first
    expect(page_block.body).to include(all_phases.url)
  end

  it "gives every projekt and the Mitmachboxen page an image, also the adopted projekt" do
    I18n.with_locale(:de) { create(:projekt, name: "Neugestaltung Marktplatz") }

    result = DemoInstance::Seeder.call

    pages = (result[:projekts] + [result[:page]]).map { |projekt| projekt.reload.page }
    expect(pages.map { |page| page.image.present? }).to all(be true)
  end

  it "creates nothing twice when it runs again" do
    DemoInstance::Seeder.call
    counts = record_counts

    travel_to(2.months.from_now) { DemoInstance::Seeder.call }

    expect(record_counts).to eq counts
  end

  it "moves the dates so that the phases still run months later" do
    DemoInstance::Seeder.call

    travel_to(4.months.from_now) do
      projekts = DemoInstance::Seeder.call[:projekts]

      expect(ProjektPhase.where(projekt: projekts).map(&:current?)).to all(be true)
    end
  end
end

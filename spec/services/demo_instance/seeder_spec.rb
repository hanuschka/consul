require "rails_helper"

describe DemoInstance::Seeder do
  let(:content) { DemoInstance.content }

  def use_url(url)
    Setting["url"] = url
    Current.settings = nil
  end

  before do
    allow(Geocoder).to receive(:search).and_return([])
    allow(MapLocations::CardImageService).to receive(:call).and_return(true)
    allow(Images::MarkAiGeneratedService).to receive(:call) do |image:, data:, **|
      image.ai_generated_in_app = true
      ServiceResult.success(image_data: data, marked: true)
    end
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
     ProjektEvent, DeficiencyReport, Offer, MunicipalPlan, NavbarItem, Image, MapLocation, ProjektLabel,
     ProjektLabeling, Idea, Idea::Category, Poll::Question, Poll::Question::Answer, Poll::Answer::MapPoint,
     Document]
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
                             "Vorhabenliste", "Ideenplattform", "Mitmachboxen"]
    submenu = NavbarItem.global.top_level.first.children.order(:position).map(&:custom_title)
    expect(submenu.size).to eq content["projekts"].count { |data| data["in_menu"] != false } + 1
    expect(submenu.first(3)).to eq ["Neugestaltung Marktplatz (alle Module)",
                                    "Leitbild Innenstadt 2035 (Kommentare)",
                                    "Ideen für den Stadtpark (Vorschläge)"]
    expect(submenu.join).not_to include "Mitmachbox am Wochenmarkt"
    expect(all_phases.projekt_phases.order(:given_order).first.type).to eq "ProjektPhase::CommentPhase"
    expect(result[:page].content_blocks.map(&:body).join).to include(all_phases.url)
    expect(ProjektPhase::VotingPhase.where.not(id: nil).map(&:description)).to all(include("drei Namen"))
  end

  it "builds the ballot of content.yml, one question per step, with pictures and a document" do
    result = DemoInstance::Seeder.call

    ballot = content["projekts"].find { |data| data["key"] == "voting" }["poll"]
    polls = Poll.where(projekt_phase: ProjektPhase::VotingPhase.where(projekt: result[:projekts]))
    expect(polls.size).to eq 2
    polls.each do |poll|
      expect(poll).to be_in_wizard_mode
      expect(poll.questions.root_questions.where(contexted_clone_of_poll_question_id: nil).count)
        .to eq ballot.size
      options = Poll::Question::Answer.where(question: poll.questions)
      expect(Image.where(imageable: options).count).to eq 4
      expect(Document.where(documentable: options).count).to eq 1
    end
  end

  it "puts the topic page of content.yml right after Projekte once it is published, and only once" do
    page = I18n.with_locale(:de) do
      SiteCustomization::Page.create!(title: "Jugend", slug: "jugendbeteiligung", status: "draft",
                                      landing: true)
    end
    top_level = -> { I18n.with_locale(:de) { NavbarItem.global.top_level.map(&:title) } }

    DemoInstance::Seeder.call

    expect(top_level.call).not_to include "Jugendbeteiligung"

    page.update!(status: "published")
    2.times { DemoInstance::Seeder.call }

    expect(top_level.call.first(3)).to eq ["Projekte", "Jugendbeteiligung", "Mängelmelder"]
    expect(NavbarItem.global.landing_pages.pluck(:linked_page_id)).to eq [page.id]
  end

  it "gives every projekt and the Mitmachboxen page an image, also the adopted projekt" do
    I18n.with_locale(:de) { create(:projekt, name: "Neugestaltung Marktplatz") }

    result = DemoInstance::Seeder.call

    pages = (result[:projekts] + [result[:page]]).map { |projekt| projekt.reload.page }
    expect(pages.map { |page| page.image.present? }).to all(be true)

    generated = pages.map(&:image).select(&:ai_generated?).map { |image| image.attachment.filename.to_s }
    projekt_images = (content["projekts"] + [content["all_phases_projekt"], content["mitmachboxen_page"]])
                     .pluck("image")
    expect(generated).to match_array(projekt_images & content["ai_generated_images"])
  end

  it "shows the range of each phase: photos, places, categories and registration, on one map" do
    DemoInstance::Seeder.call

    map = %w[latitude longitude zoom].map { |key| Setting["map.#{key}"] }
    expect(map).to eq %w[48.1372 11.5754 15]
    expect(MapLocation.default).to have_attributes(latitude: 48.1372, longitude: 11.5754, zoom: 15)
    proposals, events = I18n.with_locale(:de) do
      [Proposal.all.index_by(&:title), ProjektEvent.all.index_by(&:title)]
    end

    expect(proposals["Trinkbrunnen am Spielplatz"].image).to be_ai_generated
    expect(proposals["Trinkbrunnen am Spielplatz"].map_location).to be_present
    expect(proposals["Blühwiese statt Rasen"]).to have_attributes(image: be_present, map_location: nil)
    expect(proposals["Überdachte Sitzecke"]).to have_attributes(image: nil, map_location: be_present)
    expect(proposals["Calisthenics-Anlage"]).to have_attributes(image: nil, map_location: nil)
    expect(proposals["Bouleplatz unter den Linden"].projekt_labels.size).to eq 2
    expect(proposals.values.first.projekt_phase.feature?("form.labels")).to be true

    expect(events["Workshop Klimaanpassung"]).to have_attributes(
      registration_enabled: true, max_attendees: 30, wheelchair_accessible: true
    )
    expect(events["Jugendforum"]).to have_attributes(registration_enabled: true, max_attendees: nil)
    expect(events["Stadtteilgespräch Süd"]).to have_attributes(registration_enabled: false, image: nil)
    expect(ProjektEventRegistration.count).to eq 0

    expect(DeficiencyReport.all.count { |report| report.image.present? }).to eq 2

    ideas = I18n.with_locale(:de) { Idea.all.index_by(&:title) }
    expect(ideas.size).to eq content.dig("ideas", "items").size
    expect(Idea.active.count).to eq ideas.size - 1
    expect(ideas["Offener Bücherschrank am Marktplatz"]).to have_attributes(cached_votes_up: 11,
                                                                            image: be_present)
    expect(Idea.filter_by_quorum_reached).to eq [ideas["Offener Bücherschrank am Marktplatz"]]
    expect(ideas["Mehr Bäume in der Schulstraße"]).to have_attributes(image: nil, map_location: be_present)
    service = MapLocations::CardImageService
    MapLocation.where(mappable_type: "DeficiencyReport").find_each do |location|
      expect(service).to have_received(:call).with(map_location: location).at_least(:once)
    end
  end

  it "marks a generated projekt image that an earlier run attached unmarked" do
    DemoInstance::Seeder.call
    image = Projekt.find_by!(name: content["projekts"].first["name"]).page.image
    image.update_columns(ai_generated: false)

    DemoInstance::Seeder.call

    expect(image.reload.ai_generated?).to be true
  end

  it "fills the page from its block folder: blocks in order, sidebar and phase introduction" do
    result = DemoInstance::Seeder.call

    projekt = result[:projekts].find { |item| item.name == content["projekts"].first["name"] }
    folder = DemoInstance::CONTENT_DIR.join("blocks", content["projekts"].first["key"])
    expect(projekt.content_blocks.count).to eq folder.glob("[0-9][0-9]-*.html").size
    phase = projekt.projekt_phases.sole
    explainer = SiteCustomization::ContentBlock.find_by!(key: "projekt_footer_tab_explainer_#{phase.id}")
    sidebar = SiteCustomization::ContentBlock.find_by!(key: "projekt_sidebar_#{projekt.id}")
    expect([explainer.body, sidebar.body]).to all(include(DemoInstance::PageBlocks::MARKER))
    expect(projekt.content_blocks.map(&:body).join).not_to include("{{")
  end

  it "puts a Mitmachbox to try out on the Mitmachboxen page, answered online" do
    page = DemoInstance::Seeder.call[:page]

    phase = page.projekt_phases.sole
    expect(phase).to be_a ProjektPhase::MitmachboxPhase
    expect(phase).to be_current
    expect(phase.online_answering_enabled?).to be true
    folder = DemoInstance::CONTENT_DIR.join("blocks", content.dig("mitmachboxen_page", "key"))
    expect(page.content_blocks.count).to eq folder.glob("[0-9][0-9]-*.html").size
    expect(page.content_blocks.map(&:body).join).to include("?projekt_phase_id=#{phase.id}#projekt-footer")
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
      expect(Idea.active.count).to eq content.dig("ideas", "items").size - 1
    end
  end
end

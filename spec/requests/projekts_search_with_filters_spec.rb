require "rails_helper"

# A search term narrows the overview of projects together with the filters of the
# side column, as it does on the lists of the modules. Before, a search term switched
# every filter off while its chips still showed as chosen.
describe "Overview of projects: search together with filters", type: :request do
  let!(:park_north) { create(:projekt, name: "Stadtpark Nord", geozone_affiliated: "entire_city") }
  let!(:park_south) { create(:projekt, name: "Stadtpark Sued", geozone_affiliated: "no_affiliation") }
  let!(:cycle_path) { create(:projekt, name: "Radweg Mitte", geozone_affiliated: "entire_city") }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)

    Tag.create!(name: "Umwelt", kind: "category")
    Tag.create!(name: "Verkehr", kind: "category")
    park_north.update!(tag_list: "Umwelt")
    park_south.update!(tag_list: "Verkehr")
    cycle_path.update!(tag_list: "Umwelt")
  end

  # The list only: the navigation in the head of the page names projects as well.
  def listed
    main = Nokogiri::HTML(response.body).at_css("main")
    main.css("aside").remove

    [park_north, park_south, cycle_path].select do |projekt|
      main.text.include?(projekt.page.title)
    end
  end

  it "finds by the search term alone" do
    get projekts_path(search: "Stadtpark")

    expect(listed).to contain_exactly(park_north, park_south)
  end

  it "narrows the search by a category" do
    get projekts_path(search: "Stadtpark", tags: "Umwelt")

    expect(listed).to contain_exactly(park_north)
  end

  it "narrows the search by the area a project belongs to" do
    get projekts_path(search: "Stadtpark", geozone_affiliation: "no_affiliation")

    expect(listed).to contain_exactly(park_south)
  end

  it "narrows the search by the kind of a phase" do
    get projekts_path(search: "Stadtpark", phase_type: "ProjektPhase::ProposalPhase")

    expect(response).to have_http_status(:ok)
    expect(listed).to be_empty
  end

  it "narrows the search by a goal of sustainable development" do
    get projekts_path(search: "Stadtpark", sdg_goals: "1")

    expect(response).to have_http_status(:ok)
    expect(listed).to be_empty
  end

  it "narrows the search by a target of sustainable development" do
    get projekts_path(search: "Stadtpark", sdg_targets: "1.1")

    expect(response).to have_http_status(:ok)
    expect(listed).to be_empty
  end

  it "narrows the search to projects of single districts" do
    get projekts_path(search: "Stadtpark", geozone_affiliation: "only_geozones")

    expect(response).to have_http_status(:ok)
    expect(listed).to be_empty
  end

  # A choice that left the side column could not be taken back there.
  context "when nothing matches the choice any more" do
    let(:side_column) { Nokogiri::HTML(response.body).at_css("main aside") }

    before { Setting["extended_feature.modulewide.enable_categories"] = true }

    it "keeps the chosen category on offer" do
      get projekts_path(search: "Radweg", tags: "Verkehr")

      expect(listed).to be_empty
      expect(side_column.css("input[value='Verkehr'][checked]")).to be_present
    end

    it "keeps the chosen kind of phase on offer" do
      create(:comment_phase, projekt: cycle_path, active: true)
      create(:proposal_phase, projekt: park_north, active: true)

      get projekts_path(search: "Radweg", phase_type: "ProjektPhase::ProposalPhase")

      expect(listed).to be_empty
      expect(side_column.css("input[value='ProjektPhase::ProposalPhase'][checked]")).to be_present
    end
  end
end

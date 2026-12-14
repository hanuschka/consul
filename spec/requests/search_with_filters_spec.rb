require "rails_helper"

# A search term and the filters of the side column narrow a list together. Before, a search
# term switched every filter off while its chips still showed as chosen.
describe "Search together with filters", type: :request do
  let(:projekt) { create(:projekt, geozone_affiliated: "entire_city") }
  let(:projekt_phase) { create(:proposal_phase, projekt: projekt, active: true) }
  let(:label) { ProjektLabel.create!(projekt_phase: projekt_phase, name: "Sitzen", color: "#336699", icon: "chair") }
  let(:author) { create(:user) }

  let!(:bench_lake) { create(:proposal, title: "Bank am See", projekt_phase: projekt_phase, author: author) }
  let!(:bench_meadow) { create(:proposal, title: "Bank an der Wiese", projekt_phase: projekt_phase) }
  let!(:fountain) { create(:proposal, title: "Brunnen am Eingang", projekt_phase: projekt_phase, author: author) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def listed
    [bench_lake, bench_meadow, fountain].select { |proposal| response.body.include?(proposal.title) }
  end

  describe "in the phase tab of a project" do
    let(:path) { projekt_phase_footer_tab_page_path(projekt.page, projekt_phase) }

    it "finds by the search term alone" do
      get path, params: { search: "Bank" }, xhr: true

      expect(listed).to contain_exactly(bench_lake, bench_meadow)
    end

    it "narrows the search by a label" do
      bench_meadow.projekt_labels << label
      fountain.projekt_labels << label

      get path, params: { search: "Bank", projekt_label_ids: [label.id] }, xhr: true

      expect(response).to have_http_status(:ok)
      expect(listed).to contain_exactly(bench_meadow)
    end

    it "narrows the search to the visitor's own contributions" do
      sign_in(author)

      get path, params: { search: "Bank", my_posts_filter: "true" }, xhr: true

      expect(response).to have_http_status(:ok)
      expect(listed).to contain_exactly(bench_lake)
    end
  end

  describe "on the list of debates" do
    before { Setting["process.debates"] = "active" }

    it "names the list in the title of the page" do
      get debates_path

      expect(response).to have_http_status(:ok)
      expect(Nokogiri::HTML(response.body).at_css("title").text)
        .to start_with(I18n.t("custom.debates.index.title"))
    end
  end

  describe "on the list of proposals" do
    before { Setting["process.proposals"] = "active" }

    it "finds by the search term alone" do
      get proposals_path(search: "Bank")

      expect(listed).to contain_exactly(bench_lake, bench_meadow)
    end

    it "narrows the search to the visitor's own contributions" do
      sign_in(author)

      get proposals_path(search: "Bank", my_posts_filter: "true")

      expect(response).to have_http_status(:ok)
      expect(listed).to contain_exactly(bench_lake)
    end

    it "narrows the search by the area a project belongs to" do
      get proposals_path(search: "Bank", geozone_affiliation: "no_affiliation")

      expect(response).to have_http_status(:ok)
      expect(listed).to be_empty
    end

    it "narrows the search to projects of single districts" do
      get proposals_path(search: "Bank", geozone_affiliation: "only_geozones")

      expect(response).to have_http_status(:ok)
      expect(listed).to be_empty
    end
  end
end

require "rails_helper"

# The way back from the page of an entry leads to the phase it was opened from, with the filter,
# the sorting, the search and the page of the list that were chosen there.
describe "The way back from an entry to the list of its phase", type: :request do
  let(:projekt_phase) do
    create(:proposal_phase, active: true, start_date: 1.week.ago, end_date: 1.week.from_now)
  end
  let(:projekt_page) { projekt_phase.projekt.page }
  let(:proposal) { create(:proposal, projekt_phase: projekt_phase) }

  def back_link
    link = Nokogiri::HTML(response.body).at_css("a.dt-back-link")
    uri = URI.parse(link["href"])

    { path: uri.path, query: Rack::Utils.parse_nested_query(uri.query), anchor: uri.fragment }
  end

  def open_list(phase = projekt_phase, **choice)
    get projekt_phase_footer_tab_page_path(phase.projekt.page, phase, **choice), xhr: true
    expect(response).to have_http_status(:ok)
  end

  it "keeps the sorting, the search and the page chosen in the list" do
    get page_path(projekt_page.slug)
    open_list(order: "newest", search: "bench", page: 2)

    get proposal_path(proposal)

    expect(back_link[:path]).to eq page_path(projekt_page.slug)
    expect(back_link[:anchor]).to eq "filter-subnav"
    expect(back_link[:query]).to eq("projekt_phase_id" => projekt_phase.id.to_s, "order" => "newest",
                                    "search" => "bench", "page" => "2")
  end

  it "keeps a choice that came with the address of the project page" do
    get page_path(projekt_page.slug, projekt_phase_id: projekt_phase.id, order: "newest")

    get proposal_path(proposal)

    expect(back_link[:query]).to include("order" => "newest")
  end

  it "keeps the filter of a budget phase" do
    budget_phase = create(:budget_phase, active: true, start_date: 1.week.ago, end_date: 1.week.from_now)
    budget = budget_phase.reload.budget
    heading = budget.heading || create(:budget_heading, group: create(:budget_group, budget: budget))
    investment = create(:budget_investment, heading: heading)
    open_list(budget_phase, filter: "feasible", order: "newest")

    get budget_investment_path(budget, investment)

    expect(back_link[:query]).to include("projekt_phase_id" => budget_phase.id.to_s,
                                         "filter" => "feasible", "order" => "newest")
  end

  it "forgets the choice once the list is opened without one" do
    open_list(order: "newest")
    get page_path(projekt_page.slug)

    get proposal_path(proposal)

    expect(back_link[:query]).to eq("projekt_phase_id" => projekt_phase.id.to_s)
  end

  it "does not carry the choice of one phase over to the entry of another" do
    other_phase = create(:proposal_phase, projekt: projekt_phase.projekt, active: true)
    open_list(other_phase, order: "newest")

    get proposal_path(proposal)

    expect(back_link[:query]).to eq("projekt_phase_id" => projekt_phase.id.to_s)
  end

  it "leads to the phase for an entry opened directly by its address" do
    get proposal_path(proposal)

    expect(back_link).to eq(path: page_path(projekt_page.slug), anchor: "filter-subnav",
                            query: { "projekt_phase_id" => projekt_phase.id.to_s })
  end

  it "leads from a poll to its phase" do
    voting_phase = create(:voting_phase, active: true, start_date: 1.week.ago, end_date: 1.week.from_now)
    poll = create(:poll, projekt_phase: voting_phase)

    get poll_path(poll)

    expect(back_link).to eq(path: page_path(voting_phase.projekt.page.slug), anchor: "filter-subnav",
                            query: { "projekt_phase_id" => voting_phase.id.to_s })
  end

  it "leads from an event to its phase where the instance offers no list of events" do
    Setting["extended_feature.general.enable_projekt_events_page"] = nil
    event_phase = create(:projekt_phase, type: "ProjektPhase::EventPhase", active: true)
    event = create(:projekt_event, projekt_phase: event_phase)

    get projekt_event_path(event)

    expect(back_link).to eq(path: page_path(event_phase.projekt.page.slug), anchor: "filter-subnav",
                            query: { "projekt_phase_id" => event_phase.id.to_s })
  end

  it "leads from the form of a new entry to the phase, not to the top of the project page" do
    login_as(create(:user, :verified))

    get new_proposal_path(projekt_phase_id: projekt_phase.id, origin: "projekt")

    expect(back_link[:query]).to include("projekt_phase_id" => projekt_phase.id.to_s)
    expect(back_link[:anchor]).to eq "filter-subnav"
  end
end

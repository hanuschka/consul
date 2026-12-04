require "rails_helper"

describe Projekts::ListItemComponent, type: :component do
  let(:projekt) { create(:projekt) }

  before do
    projekt.projekt_phases.destroy_all
  end

  def render_card
    render_inline(Projekts::ListItemComponent.new(projekt: Projekt.find(projekt.id)))
  end

  def phase_url(phase)
    "#{projekt.page.url}?projekt_phase_id=#{phase.id}#projekt-footer"
  end

  it "links a single phase straight into its tab on the project page" do
    phase = create(:proposal_phase, projekt: projekt, active: true, phase_tab_name: "Ideen sammeln")

    render_card

    expect(page).not_to have_css(".projekt-list-item--phases p")
    expect(page).not_to have_css(".projekt-list-item--phase-menu")

    row = page.find(".projekt-list-item--phases > a.dt-detail-row")
    expect(row[:href]).to eq phase_url(phase)
    expect(row).to have_css("i.fas.fa-lightbulb[aria-hidden='true']")
    expect(row).to have_css(".dt-detail-row--text", text: "Ideen sammeln")
    expect(row).to have_css(".dt-detail-row--text .dt-sr", text: I18n.t("custom.projekts.list_item.in_projekt", title: projekt.page.title))
    expect(row).to have_css("i.fa-chevron-right.dt-detail-row--go[aria-hidden='true']")
  end

  it "opens the poll of a voting phase, and the tab of a voting phase that has none yet" do
    with_poll = create(:voting_phase, projekt: projekt, active: true, phase_tab_name: "Erste Runde")
    create(:poll, projekt_phase: with_poll)
    first = with_poll.reload.polls.min_by(&:id)
    without_poll = create(:voting_phase, projekt: projekt, active: true, phase_tab_name: "Zweite Runde")
    Poll.where(projekt_phase_id: without_poll.id).delete_all

    render_card

    expect(with_poll.polls.count).to eq 2
    expect(page.find("a.dt-detail-row", text: "Erste Runde", visible: :all)[:href]).to eq "/polls/#{first.to_param}"
    expect(page.find("a.dt-detail-row", text: "Zweite Runde", visible: :all)[:href]).to eq phase_url(without_poll)
  end

  it "folds several phases into one row that opens to each of them" do
    proposals = create(:proposal_phase, projekt: projekt, active: true)
    first_poll = create(:voting_phase, projekt: projekt, active: true, phase_tab_name: "Erste Runde")
    second_poll = create(:voting_phase, projekt: projekt, active: true, phase_tab_name: "Zweite Runde")

    render_card

    menu = page.find(".projekt-list-item--phases > details.projekt-list-item--phase-menu")
    expect(menu[:open]).to be_nil
    expect(menu).to have_css("summary.dt-detail-row", text: I18n.t("custom.projekts.list_item.phases_count", count: 3))
    expect(menu).to have_css("summary .dt-sr", text: I18n.t("custom.projekts.list_item.in_projekt", title: projekt.page.title))
    expect(menu).to have_css("summary i.fa-chevron-down[aria-hidden='true']")

    links = menu.all("ul.dt-detail-rows > li > a.dt-detail-row", visible: :all)
    expect(links.map { |link| link[:href] }).to match_array [
      phase_url(proposals), "/polls/#{first_poll.reload.poll.to_param}", "/polls/#{second_poll.reload.poll.to_param}"
    ]
    expect(menu).to have_css("a.dt-detail-row i.fa-vote-yea", visible: :all, count: 2)
    expect(menu).to have_css("a.dt-detail-row", text: "Erste Runde", visible: :all)
    expect(menu).to have_css("a.dt-detail-row", text: "Zweite Runde", visible: :all)
  end

  it "leaves out what does not run or is not shown to citizens" do
    create(:proposal_phase, projekt: projekt, active: false)
    create(:voting_phase, projekt: projekt, active: true, frontend_visibility: false)

    render_card

    expect(page).not_to have_css(".projekt-list-item--phases")
  end

  it "counts only the phases it shows" do
    shown = create(:proposal_phase, projekt: projekt, active: true)
    create(:voting_phase, projekt: projekt, active: false)

    render_card

    expect(page).not_to have_css(".projekt-list-item--phase-menu")
    expect(page.find(".projekt-list-item--phases > a.dt-detail-row")[:href]).to eq phase_url(shown)
  end

  it "keeps the title as the link of the card and the foot only for the eye" do
    create(:proposal_phase, projekt: projekt, active: true)

    render_card

    expect(page).to have_css("a.resource-item--title[href='#{projekt.page.url}']")
    expect(page).to have_css(
      ".resource-item--footer-section a.projekt-list-item--go[href='#{projekt.page.url}'][tabindex='-1'][aria-hidden='true']",
      text: I18n.t("custom.projekts.index.to_projekt")
    )
    expect(page).to have_css("a.projekt-list-item--go i.fa-arrow-right")
    expect(page).to have_css("a:not([tabindex='-1'])", count: 2)
  end

  it "names no phases and opens a new tab where the project takes part elsewhere" do
    create(:proposal_phase, projekt: projekt, active: true)
    projekt.projekt_settings.find_by!(key: "projekt_option.general.external_participation_link")
           .update!(value: "https://example.org/mitmachen")

    render_card

    expect(page).not_to have_css(".projekt-list-item--phases")
    expect(page).to have_css("a.resource-item--title[href='https://example.org/mitmachen'][target='_blank']")
    expect(page).to have_css("a.projekt-list-item--go[href='https://example.org/mitmachen'][target='_blank'] " \
                             "i.fa-external-link-alt")
  end
end

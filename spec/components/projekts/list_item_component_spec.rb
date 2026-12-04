require "rails_helper"

describe Projekts::ListItemComponent, type: :component do
  let(:projekt) { create(:projekt) }

  before do
    projekt.projekt_phases.destroy_all
  end

  def render_card
    render_inline(Projekts::ListItemComponent.new(projekt: Projekt.find(projekt.id)))
  end

  def kind_name(factory)
    build(factory).model_name.human
  end

  it "names every kind of phase that runs once, however many phases of it there are" do
    create_list(:voting_phase, 3, projekt: projekt, active: true)
    create(:proposal_phase, projekt: projekt, active: true)

    render_card

    expect(page).to have_css(".projekt-list-item--phases-label", text: I18n.t("custom.projekts.list_item.phases"))
    expect(page).to have_css("ul.resource-topics.-phases li.resource-topic", count: 2)
    expect(page).to have_css("li.resource-topic i.fas.fa-vote-yea[aria-hidden='true'] + .resource-topic--name",
                             text: kind_name(:voting_phase))
    expect(page).to have_css("li.resource-topic i.fas.fa-lightbulb + .resource-topic--name",
                             text: kind_name(:proposal_phase))
    expect(page).not_to have_css(".resource-topic.-more")
  end

  it "shows three kinds and counts the rest, naming them for who does not see the marks" do
    %i[proposal_phase voting_phase budget_phase comment_phase formular_phase].each do |factory|
      create(factory, projekt: projekt, active: true)
    end

    render_card

    expect(page).to have_css("ul.resource-topics.-phases li.resource-topic:not(.-more)", count: 3)
    expect(page).to have_css("li.resource-topic.-more [aria-hidden='true']", text: "+ 2")

    rest = page.find("li.resource-topic.-more .dt-sr").text
    shown = page.all("li.resource-topic:not(.-more) .resource-topic--name").map(&:text)
    all_kinds = %i[proposal_phase voting_phase budget_phase comment_phase formular_phase].map { |factory| kind_name(factory) }

    expect(all_kinds - shown).to all(satisfy { |name| rest.include?(name) })
  end

  it "takes the name the phases of a kind were given, as long as they agree on one" do
    create_list(:proposal_phase, 2, projekt: projekt, active: true, phase_tab_name: "Ideen sammeln")
    create(:voting_phase, projekt: projekt, active: true, phase_tab_name: "Erste Runde")
    create(:voting_phase, projekt: projekt, active: true, phase_tab_name: "Zweite Runde")

    render_card

    expect(page).to have_css("li.resource-topic .resource-topic--name", text: "Ideen sammeln", count: 1)
    expect(page).to have_css("li.resource-topic .resource-topic--name", text: kind_name(:voting_phase), count: 1)
    expect(page).not_to have_content("Erste Runde")
  end

  it "leaves out what does not run or is not shown to citizens" do
    create(:proposal_phase, projekt: projekt, active: false)
    create(:voting_phase, projekt: projekt, active: true, frontend_visibility: false)

    render_card

    expect(page).not_to have_css(".projekt-list-item--phases")
  end

  it "links the card once, by its title: the marks are no links and the foot is only for the eye" do
    create(:proposal_phase, projekt: projekt, active: true)

    render_card

    expect(page).not_to have_css(".projekt-list-item--phases a")
    expect(page).not_to have_css(".projekt-phase-link")
    expect(page).to have_css("a.resource-item--title[href='#{projekt.page.url}']")
    expect(page).to have_css(
      ".resource-item--footer-section a.projekt-list-item--go[href='#{projekt.page.url}'][tabindex='-1'][aria-hidden='true']",
      text: I18n.t("custom.projekts.index.to_projekt")
    )
    expect(page).to have_css("a.projekt-list-item--go i.fa-arrow-right")
    expect(page).to have_css("a:not([tabindex='-1'])", count: 1)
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

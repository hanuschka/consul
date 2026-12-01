require "rails_helper"

describe "Switching phases in the projekt page footer", type: :system do
  let(:projekt) { create(:projekt) }
  let!(:comment_phase) do
    projekt.projekt_phases.create!(type: "ProjektPhase::CommentPhase", active: true, phase_tab_name: "Talk")
  end
  let!(:proposal_phase) do
    projekt.projekt_phases.create!(type: "ProjektPhase::ProposalPhase", active: true, phase_tab_name: "Ideas")
  end
  let!(:proposal) { create(:proposal, projekt_phase: proposal_phase, title: "More trees on the square") }

  it "loads the other phase's tab in place and keeps the address in step" do
    visit page_path(projekt.page.slug)

    expect(page).to have_css("li#filter-subnav-#{comment_phase.id}.is-active")
    expect(page).to have_css("#footer-content #new_comments_component")

    find("#filter-subnav-#{proposal_phase.id} a.projekt-footer-phase-link").click

    expect(page).to have_css("li#filter-subnav-#{proposal_phase.id}.is-active")
    expect(page).to have_no_css("li#filter-subnav-#{comment_phase.id}.is-active")
    expect(page).to have_no_css("#footer-content.show-loader")
    expect(page).to have_css("#footer-content", text: "More trees on the square")
    expect(page).to have_no_css("#footer-content #new_comments_component")
    expect(page).to have_current_path(/projekt_phase_id=#{proposal_phase.id}/)
  end

  it "keeps the page where it is while switching phases" do
    visit page_path(projekt.page.slug)
    expect(page).to have_css("li#filter-subnav-#{comment_phase.id}.is-active")

    page.execute_script("document.body.style.paddingBottom = '3000px'")
    page.execute_script("window.scrollTo(0, document.querySelector('#filter-subnav').getBoundingClientRect().top + window.scrollY - 300)")
    before = page.evaluate_script("window.scrollY")
    expect(before).to be > 0
    page.execute_script("window.__scrolls = []; window.addEventListener('scroll', function() { window.__scrolls.push(window.scrollY) })")

    find("#filter-subnav-#{proposal_phase.id} a.projekt-footer-phase-link").click

    expect(page).to have_css("#footer-content", text: "More trees on the square")
    sleep 0.8

    expect(page.evaluate_script("window.scrollY")).to be_within(2).of(before)
    expect(page.evaluate_script("window.__scrolls")).to all(be_within(2).of(before))
  end
end

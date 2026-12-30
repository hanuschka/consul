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

  describe "sorting the list of the opened phase" do
    before { create(:proposal, projekt_phase: proposal_phase, title: "A bench by the pond") }

    def open_proposals_and_scroll(offset)
      visit page_path(projekt.page.slug, projekt_phase_id: proposal_phase.id)
      expect(page).to have_css("#footer-content", text: "More trees on the square")
      expect(page).to have_css(".js-filter-dropdown-link", visible: :all, minimum: 2)

      page.execute_script("document.body.style.paddingBottom = '3000px'")
      page.execute_script("var t = document.getElementById('footer-content').getBoundingClientRect().top; " \
                          "window.scrollTo(0, t + window.scrollY - #{offset})")
      page.execute_script(<<~JS)
        window.__scrolls = [];
        window.addEventListener("scroll", function() { window.__scrolls.push(window.scrollY); });
        window.__loading = [];
        var block = document.getElementById("footer-content");
        new MutationObserver(function() {
          if (block.classList.contains("show-loader")) {
            window.__loading.push([block.offsetHeight, block.style.minHeight]);
          }
        }).observe(block, { attributes: true, attributeFilter: ["class"] });
        window.__heightBefore = block.offsetHeight;
      JS
    end

    def choose_other_order
      page.execute_script("document.querySelectorAll('.js-filter-dropdown-link')[1].click()")
      expect(page).to have_no_css("#footer-content.show-loader", wait: 5)
      expect(page).to have_css("#footer-content", text: "More trees on the square")
      sleep 0.8
    end

    it "keeps the page where it is and the block as high as it was while the list loads" do
      open_proposals_and_scroll(200)
      before = page.evaluate_script("window.scrollY")
      expect(before).to be > 0

      choose_other_order

      expect(page.evaluate_script("window.scrollY")).to be_within(2).of(before)
      expect(page.evaluate_script("window.__scrolls")).to all(be_within(2).of(before))
      height_before = page.evaluate_script("window.__heightBefore")
      expect(page.evaluate_script("window.__loading"))
        .to all(match([be_within(2).of(height_before), "#{height_before}px"]))
      expect(page.evaluate_script("document.getElementById('footer-content').style.minHeight")).to eq ""
    end

    it "brings the head of the phase back into view when the visitor stands far below it" do
      open_proposals_and_scroll(-1200)

      choose_other_order

      head = "document.querySelector('#footer-content .phase-head')"
      expect(page.evaluate_script("#{head}.getBoundingClientRect().top")).to be_between(0, 400)
    end
  end
end

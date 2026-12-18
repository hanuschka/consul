require "rails_helper"

describe "Spacing of the hint for an empty introduction of a phase", type: :system do
  let!(:initial_window_size) { Capybara.current_window.size }

  after { Capybara.current_window.resize_to(*initial_window_size) }

  def resize_viewport_to(width)
    window = Capybara.current_window
    window.resize_to(width, 900)
    missing_width = width - page.evaluate_script("window.innerWidth")

    if missing_width.nonzero?
      window.resize_to(width + missing_width, 900)
    end

    expect(page.evaluate_script("window.innerWidth")).to eq width
  end

  # The column of the introduction follows the head of the phase or the bar of a list. The
  # wrapper of the bar has no box of its own, on a phone the bar neither: there its lines count.
  def gaps_around_intro
    page.evaluate_script(<<~JS)
      (function () {
        var column = document.querySelector("#footer-content .phase-intro");
        var above = column.previousElementSibling;
        var lines = ".list-toolbar, .list-toolbar--main, .list-toolbar--controls";
        var bottoms = [above].concat(Array.from(above.querySelectorAll(lines)))
          .map(function (element) { return element.getBoundingClientRect(); })
          .filter(function (box) { return box.height > 0; })
          .map(function (box) { return box.bottom; });
        var hint = column.querySelector(".content-block-empty-hint-wrap").getBoundingClientRect();

        return [
          Math.round(hint.top - Math.max.apply(null, bottoms)),
          Math.round(column.nextElementSibling.getBoundingClientRect().top - hint.bottom)
        ];
      })()
    JS
  end

  context "for an admin" do
    before { login_as(create(:administrator).user) }

    { formular_phase: "the formular", proposal_phase: "the list" }.each do |factory, content|
      [1280, 390].each do |width|
        it "keeps the same gap to #{content} below as to what stands above at #{width} px" do
          phase = create(factory, active: true)
          resize_viewport_to(width)

          visit page_path(phase.projekt.page.slug)

          expect(page).to have_css "#footer-content .phase-intro > .content-block-empty-hint-wrap " \
                                   ".content-block-empty-hint"

          gap_above, gap_below = gaps_around_intro

          expect(gap_above).to be_between(12, 24)
          expect(gap_below).to eq gap_above
        end
      end
    end

    it "leaves no gap behind in the user view, where the hint is hidden" do
      phase = create(:formular_phase, active: true)

      visit page_path(phase.projekt.page.slug)

      expect(page).to have_css "#footer-content .phase-intro .content-block-empty-hint"

      find(".js-user-view-button").click

      expect(page).to have_css("body.-preview-mode")
      expect(page).to have_no_css ".content-block-empty-hint", visible: :visible
      expect(page.evaluate_script(
        "document.querySelector('#footer-content .phase-intro').getBoundingClientRect().height"
      )).to eq 0
    end
  end

  context "for a visitor" do
    it "shows neither a hint nor its column where the introduction is empty" do
      phase = create(:proposal_phase, active: true)

      visit page_path(phase.projekt.page.slug)

      expect(page).to have_css "#footer-content .phase-head"
      expect(page).not_to have_css ".content-block-empty-hint"
      expect(page).not_to have_css "#footer-content .phase-intro"
    end
  end
end

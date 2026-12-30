require "rails_helper"

describe "The time line in the head of a phase", type: :system do
  let(:phase) { create(:proposal_phase, active: true, start_date: 20.days.ago, end_date: 3.days.ago) }

  # The window is shared by all system specs: it gets its size back, as with :small_window.
  before { @window_size = Capybara.current_window.size }
  after { Capybara.current_window.resize_to(*@window_size) }

  # Room between the dot on the line and the date beside it, in pixels, on both ends.
  def room
    page.evaluate_script(<<~JS)
      (function() {
        var line = document.querySelector(".phase-head--line");
        var dates = document.querySelectorAll(".phase-head--timeline .phase-head--date");
        var box = line.getBoundingClientRect();
        var dot = getComputedStyle(line, "::after");
        var middle = box.left + parseFloat(dot.left);
        var half = parseFloat(dot.width) / 2;
        return {
          start: (middle - half) - dates[0].getBoundingClientRect().right,
          end: dates[1].getBoundingClientRect().left - (middle + half)
        };
      })()
    JS
  end

  [1440, 390].each do |width|
    it "keeps the dot of a finished phase off the end date at #{width} px" do
      page.current_window.resize_to(width, 900)

      visit page_path(phase.projekt.page.slug, projekt_phase_id: phase.id)

      expect(page).to have_css(".phase-head--line[style*='--phase-progress: 100%']")
      expect(room["end"]).to be >= 6
    end
  end

  it "keeps the dot of a phase not yet begun off the start date" do
    phase.update!(start_date: 3.days.from_now, end_date: 20.days.from_now)

    visit page_path(phase.projekt.page.slug, projekt_phase_id: phase.id)

    expect(page).to have_css(".phase-head--line[style*='--phase-progress: 0%']")
    expect(room["start"]).to be >= 6
  end
end

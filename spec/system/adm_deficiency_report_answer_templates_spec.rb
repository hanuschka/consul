require "rails_helper"

describe "Answer template list in /adm", type: :system do
  let!(:initial_window_size) { Capybara.current_window.size }
  let(:long_text) { "Wir haben Ihr Anliegen an das zuständige Fachamt weitergeleitet. " * 4 }

  before do
    DeficiencyReport::OfficialAnswerTemplate.create!(title: "Weitergeleitet", text: "<p>#{long_text}</p>")
    login_as(create(:deficiency_report_officer).user)
  end

  after { Capybara.current_window.resize_to(*initial_window_size) }

  def resize_viewport_to(width)
    window = Capybara.current_window
    window.resize_to(width, 800)
    missing_width = width - page.evaluate_script("window.innerWidth")

    window.resize_to(width + missing_width, 800) if missing_width.nonzero?

    expect(page.evaluate_script("window.innerWidth")).to eq width
  end

  it "shows the actions beside a 200-character text at 1280 px without scrolling the table" do
    visit adm_deficiency_reports_official_answer_templates_path
    resize_viewport_to(1280)

    expect(page).to have_css("tbody tr", count: 1)
    expect(find("tbody td", match: :first).text.length).to eq 200

    table_scrolls = page.evaluate_script(<<~JS)
      (function() {
        var wrapper = document.querySelector(".kern-table-responsive");
        return wrapper.scrollWidth > wrapper.clientWidth;
      })()
    JS
    actions_right_edge = page.evaluate_script(
      "document.querySelector('tbody tr td:last-child').getBoundingClientRect().right"
    )

    expect(table_scrolls).to be false
    expect(actions_right_edge).to be <= 1280
  end
end

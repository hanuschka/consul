require "rails_helper"

describe "Breadcrumb in /adm", type: :system do
  let(:projekt_phase) do
    create(:projekt_phase, :voting_phase, phase_tab_name: "Abstimmung zum Radverkehrskonzept")
  end
  let(:poll) { create(:poll, projekt_phase: projekt_phase) }
  let(:question) { create(:poll_question, poll: poll, title: "Welche Maßnahme ist Ihnen am wichtigsten?") }
  let(:answer) { create(:poll_question_answer, question: question, title: "Mehr Abstellplätze") }

  before do
    projekt_phase.projekt.page.update!(title: "Radverkehrskonzept Innenstadt")
    login_as(create(:administrator).user)
  end

  after { page.driver.browser.manage.window.resize_to(1200, 800) }

  def visit_at(width, path)
    page.driver.browser.manage.window.resize_to(width, 900)
    visit path
    expect(page).to have_css(".breadcrumb-list")
    expect(page.evaluate_script("window.innerWidth")).to be_within(20).of(width)
  end

  def answer_page
    edit_adm_projekts_phase_poll_question_poll_question_answer_path(projekt_phase, question, answer)
  end

  # Every entry a sighted user sees: its role, whether its name is cut and how
  # wide the name is.
  def visible_entries
    page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(".breadcrumb-list > .breadcrumb-item[data-breadcrumb-role]"))
        .filter(function(item) { return !item.hidden && !item.classList.contains("is-sr-only"); })
        .map(function(item) {
          var label = item.querySelector(".breadcrumb-label");
          return { role: item.dataset.breadcrumbRole, text: label.textContent.trim(),
                   width: label.clientWidth, shortened: label.scrollWidth > label.clientWidth + 1 };
        })
    JS
  end

  def unreadable(entries)
    entries.select { |entry| entry["shortened"] && entry["width"] < 80 }
  end

  it "keeps every visible entry readable with six entries at 1100 pixels" do
    visit_at(1100, answer_page)
    sleep 0.5

    # Measured without relying on the markup of the fix, so that the example
    # fails on the old breadcrumb too.
    labels = page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(".breadcrumb-list .breadcrumb-label"))
        .filter(function(label) {
          return label.getClientRects().length > 0 && !label.closest(".is-sr-only");
        })
        .map(function(label) {
          return { text: label.textContent.trim(), width: label.clientWidth,
                   shortened: label.scrollWidth > label.clientWidth + 1 };
        })
    JS
    squeezed = labels.reject { |label| label["text"].empty? }
                     .select { |label| label["width"] < 80 && (label["shortened"] || label["width"] < 30) }

    expect(labels.size).to be >= 2
    expect(squeezed).to be_empty
  end

  it "keeps the first entry and the parent at 1100 pixels and names the current page in the title" do
    visit_at(1100, answer_page)

    expect(visible_entries.map { |entry| entry["role"] }).to eq %w[first parent]
    expect(page).to have_css(".breadcrumb-item.is-sr-only[aria-current='page']",
                             text: I18n.t("adm.projekts.poll_question_answers.edit.title"), visible: :all)
    expect(page).to have_css("h1", text: I18n.t("adm.projekts.poll_question_answers.edit.title"))
  end

  it "shows the first entry, the parent and the current page and moves the others into the menu" do
    projekt_phase.projekt.page.update!(title: "Radweg Nord")
    question.update!(title: "Ihre Meinung?")
    visit_at(1440, answer_page)

    expect(page).to have_css(".breadcrumb-item--overflow:not([hidden])")
    expect(visible_entries.map { |entry| entry["role"] }).to include("first", "parent", "current")
    expect(unreadable(visible_entries)).to be_empty

    click_button I18n.t("components.adm.header_component.more_levels")

    within(".breadcrumb-overflow-menu") do
      expect(page).to have_text "Abstimmung zum Radverkehrskonzept"
    end
  end

  it "lists the collapsed entries in order in the menu, with links" do
    visit_at(1100, answer_page)
    click_button I18n.t("components.adm.header_component.more_levels")

    within(".breadcrumb-overflow-menu") do
      expect(page).to have_link I18n.t("adm.projekts.phases.poll_questions.title"),
                                href: poll_questions_adm_projekts_phase_path(projekt_phase)
      expect(all("li", visible: true).map(&:text)).to eq [
        "Abstimmung zum Radverkehrskonzept", I18n.t("adm.projekts.phases.poll_questions.title")
      ]
    end
  end

  it "opens and closes the menu with the keyboard" do
    visit_at(1100, answer_page)
    button = find("button.breadcrumb-overflow-button")

    button.send_keys(:enter)
    expect(page).to have_css(".breadcrumb-overflow-menu.is-open")
    expect(button["aria-expanded"]).to eq "true"

    first(".breadcrumb-overflow-menu a").send_keys(:escape)
    expect(page).not_to have_css(".breadcrumb-overflow-menu.is-open")
    focused = page.evaluate_script("document.activeElement.className")
    expect(focused).to include "breadcrumb-overflow-button"
  end

  it "shows short paths in full" do
    visit_at(1100, adm_homepage_path)

    expect(page).to have_css(".breadcrumb-list > .breadcrumb-item[data-breadcrumb-role]", count: 2)
    expect(page).not_to have_css(".breadcrumb-item--overflow:not([hidden])")
    expect(visible_entries.none? { |entry| entry["shortened"] }).to be true
  end

  it "stays inside the page on a phone and keeps the back button and the parent" do
    visit_at(390, answer_page)

    expect(page).to have_css(".breadcrumb-item--overflow:not([hidden])")
    expect(page).to have_css(".breadcrumb-back-button")
    expect(visible_entries.map { |entry| entry["role"] }).to include "parent"
    expect(unreadable(visible_entries)).to be_empty

    widths = page.evaluate_script(
      "[document.documentElement.scrollWidth, document.documentElement.clientWidth, " \
      "Math.round(document.querySelector('.breadcrumb-list').getBoundingClientRect().right)]"
    )
    expect(widths[0]).to be <= widths[1]
    expect(widths[2]).to be <= widths[1]
  end

  it "keeps every entry of the path for screen readers" do
    visit_at(390, answer_page)
    expect(page).to have_css(".breadcrumb-item--overflow:not([hidden])")

    reachable = page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll(".breadcrumb-list > .breadcrumb-item[data-breadcrumb-role]:not([hidden]) .breadcrumb-label, .breadcrumb-overflow-menu li:not([hidden])"))
        .map(function(element) { return element.textContent.trim(); })
    JS

    expect(reachable).to include("Radverkehrskonzept Innenstadt", "Abstimmung zum Radverkehrskonzept",
                                 I18n.t("adm.projekts.phases.poll_questions.title"),
                                 "Welche Maßnahme ist Ihnen am wichtigsten?",
                                 I18n.t("adm.projekts.poll_question_answers.edit.title"))
  end
end

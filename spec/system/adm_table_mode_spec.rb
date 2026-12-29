require "rails_helper"

describe "Table mode of the lists in /adm", type: :system do
  let(:investment) { create(:budget_investment, title: "Benches by the pond") }
  let(:projekt_phase) { investment.budget.projekt_phase }
  let(:list_path) { budget_investments_adm_projekts_phase_path(projekt_phase) }

  before do
    login_as(create(:administrator).user)
    @window_size = page.current_window.size
    page.current_window.resize_to(1400, 900)
  end

  after { page.current_window.resize_to(*@window_size) }

  def label(key)
    I18n.t("components.adm.index_table_component.#{key}")
  end

  def switch(key)
    find("button.adm-table-mode-toggle", text: label(key)).click
  end

  def left_of(selector)
    evaluate_script("document.querySelector(arguments[0]).getBoundingClientRect().left", selector)
  end

  def table_width
    evaluate_script("document.querySelector('.kern-table-responsive').getBoundingClientRect().width")
  end

  it "hides the left menu and gives the list its width, on every list and after a reload" do
    visit list_path
    expect(page).to have_css "#adm-sidebar"
    width = table_width

    switch(:table_mode_start)

    expect(page).to have_no_css "#adm-sidebar"
    expect(table_width).to be >= width + 290

    visit list_path
    expect(page).to have_css "button.adm-table-mode-toggle", text: label(:table_mode_end)
    expect(page).to have_no_css "#adm-sidebar"

    visit adm_users_path
    expect(page).to have_css "button.adm-table-mode-toggle"
    expect(page).to have_no_css "#adm-sidebar"

    switch(:table_mode_end)
    expect(page).to have_css "#adm-sidebar"
  end

  it "leaves the left menu on a page without a list" do
    visit list_path
    switch(:table_mode_start)
    expect(page).to have_no_css "#adm-sidebar"

    find("th[data-field='title'] a", text: investment.title).click

    expect(page).to have_css "#adm-sidebar"
    expect(page).to have_no_css "button.adm-table-mode-toggle"
  end

  it "keeps the filter that was set before" do
    other = create(:budget_investment, title: "Drinking fountain", heading: investment.heading)
    visit list_path
    title = find("th[data-field='title'][scope='col']")
    title.find("[data-action='table-header#toggleFilterMenu']").click
    title.find("input[type='text']").set("Benches")
    title.find(".kern-btn[data-action*='applyFilter']").click
    expect(page).to have_no_content other.title

    switch(:table_mode_start)

    expect(page).to have_no_css "#adm-sidebar"
    expect(page).to have_no_content other.title
    expect(page).to have_content investment.title
  end

  it "keeps the title in place while the list scrolls sideways" do
    6.times do |n|
      create(:budget_assignment_field, budget: investment.budget, name: "A rather long field name #{n}")
    end
    visit list_path
    switch(:table_mode_start)
    expect(page).to have_no_css "#adm-sidebar"

    scrolled = evaluate_script("(function(e) { e.scrollLeft = 5000; return e.scrollLeft })" \
                               "(document.querySelector('.kern-table-responsive'))")

    expect(scrolled).to be > 300
    edge = left_of(".kern-table-responsive")
    expect(left_of("th[scope='row'][data-field='title']")).to be_within(2).of(edge)
    expect(left_of("th[scope='col'][data-field='title']")).to be_within(2).of(edge)
  end

  it "does not offer the mode where the left menu is hidden anyway" do
    page.current_window.resize_to(500, 900)
    visit list_path

    expect(page).to have_content investment.title
    expect(page).to have_no_css "button.adm-table-mode-toggle"
  end
end

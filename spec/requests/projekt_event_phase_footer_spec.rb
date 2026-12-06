require "rails_helper"

describe "The events of an event phase on the projekt page", type: :request do
  let(:projekt) { create(:projekt) }
  let(:phase) { ProjektPhase::EventPhase.create!(projekt: projekt, active: true) }
  let(:page) { projekt.page }
  let(:start) { 1.week.from_now.change(hour: 18, min: 0) }

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
  end

  def event(**attributes)
    create(:projekt_event, **{ projekt_phase: phase, datetime: start }.merge(attributes))
  end

  def html
    Capybara.string(response.body)
  end

  def tab(**params)
    get projekt_phase_footer_tab_page_path(page, phase, **params), xhr: true
    expect(response).to have_http_status(:ok)
    # The tab comes as a script that puts its markup into the page.
    Capybara.string(response.body.gsub("\\n", "\n").gsub(/\\(["'\/])/, '\1'))
  end

  it "opens on what is coming, as the overview of events" do
    event(title: "Walk through the park")
    event(title: "Autumn fair", datetime: 2.weeks.ago)

    get page_path(page.slug, projekt_phase_id: phase.id)

    expect(html).to have_css(".projekt-event-item-new", text: "Walk through the park")
    expect(html).not_to have_css(".projekt-event-item-new", text: "Autumn fair")
  end

  it "opens on all events when nothing is coming" do
    event(title: "Autumn fair", datetime: 2.weeks.ago)

    get page_path(page.slug, projekt_phase_id: phase.id)

    expect(html).to have_css(".projekt-event-item-new", text: "Autumn fair")
  end

  it "has the bar of the overview with search, time filter and count" do
    event

    get page_path(page.slug, projekt_phase_id: phase.id)

    head = html.find("#footer-content .list-head")
    expect(head).to have_css("input[name='search'][placeholder='#{I18n.t("custom.list_toolbar.search_placeholder.events")}']")
    expect(head.all("a[href*='filter=']").map { |link| link["href"][/filter=(\w+)/, 1] })
      .to match_array(%w[incoming all past])
    expect(head).to have_css(".list-toolbar--count", text: I18n.t("custom.list_toolbar.count.events", count: 1))
    expect(head).not_to have_css(".js-resource-list-switch-view")
  end

  it "does not link to the project the visitor is in" do
    event(title: "Walk through the park")

    get page_path(page.slug, projekt_phase_id: phase.id)

    item = html.find(".projekt-event-item-new", text: "Walk through the park")
    expect(item).not_to have_link(href: page_path(page.slug))
  end

  it "searches the events of the phase in the tab loaded on its own" do
    event(title: "Walk through the park")
    event(title: "Planning workshop")

    markup = tab(search: "workshop")

    expect(markup).to have_css(".projekt-event-item-new", text: "Planning workshop")
    expect(markup).not_to have_css(".projekt-event-item-new", text: "Walk through the park")
  end
end

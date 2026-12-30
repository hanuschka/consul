require "rails_helper"

describe "Category filter above the map of a point-of-interest phase", type: :system do
  let(:projekt) { create(:projekt, activated: true) }
  let(:phase) do
    ProjektPhase::PointOfInterestPhase.create!(projekt: projekt, active: true,
                                                start_date: 1.week.ago, end_date: 1.week.from_now)
  end
  let!(:wickelort) do
    ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: "Wickelort", color: "#4e8f2b", icon: "baby")
  end
  let!(:stillort) do
    ProjektPointOfInterestCategory.create!(projekt_phase: phase, name: "Stillort", color: "#e8850c", icon: "female")
  end
  let(:bar) { ".projekt-point-of-interest-toolbar" }

  def create_pin(category)
    latitude = Setting["map.latitude"].to_f
    longitude = Setting["map.longitude"].to_f
    geometry = { "type" => "Point", "coordinates" => [longitude, latitude] }
    point = { "type" => "FeatureCollection",
              "features" => [{ "type" => "Feature", "properties" => {}, "geometry" => geometry }] }

    phase.projekt_point_of_interest_pins.create!(
      author: create(:user), projekt_point_of_interest_category: category,
      map_location_attributes: { latitude: latitude, longitude: longitude, zoom: 15, features: point }
    )
  end

  def chip(name)
    find("#{bar} .projekt-point-of-interest-filter--chip", text: name)
  end

  def switch_pin_creation(value)
    phase.settings.find_or_initialize_by(key: "feature.general.users_can_create_pins").update!(value: value)
  end

  it "shows every category in its colour with its pin count and without a label" do
    2.times { create_pin(wickelort) }
    create_pin(stillort)

    visit page_path(projekt.page.slug, projekt_phase_id: phase.id)

    expect(page).not_to have_content("Kategorie:")
    expect(chip("Wickelort")[:class]).to include "-active"
    expect(chip("Wickelort")[:style]).to include "--category-color: #4e8f2b"
    expect(chip("Wickelort")).to have_css(".projekt-point-of-interest-filter--count", exact_text: "2")
    expect(chip("Wickelort")).to have_css("i.fa-baby")
    expect(chip("Stillort")[:class]).to include "-active"
    expect(chip("Stillort")).to have_css(".projekt-point-of-interest-filter--count", exact_text: "1")
  end

  it "keeps the picked category in colour and fades the others" do
    create_pin(wickelort)
    create_pin(stillort)

    visit page_path(projekt.page.slug, projekt_phase_id: phase.id)
    chip("Stillort").click

    expect(page).to have_css("#{bar} .projekt-point-of-interest-filter--chip.-inactive", text: "Wickelort")
    expect(chip("Stillort")[:class]).to include "-active"
    expect(chip("Stillort")[:class]).not_to include "-inactive"
  end

  it "keeps the page where it is while filtering" do
    create_pin(wickelort)
    create_pin(stillort)

    visit page_path(projekt.page.slug, projekt_phase_id: phase.id)
    expect(page).to have_css(bar)
    page.execute_script("document.body.style.paddingBottom = '3000px'")
    page.execute_script("window.scrollTo(0, document.querySelector('#{bar}').getBoundingClientRect().top + window.scrollY - 300)")
    before = page.evaluate_script("window.scrollY")
    expect(before).to be > 0

    page.execute_script("window.__scrolls = []; window.addEventListener('scroll', function() { window.__scrolls.push(window.scrollY) })")
    chip("Stillort").click

    expect(page).to have_css("#{bar} .projekt-point-of-interest-filter--chip.-inactive", text: "Wickelort")
    sleep 0.8
    scroll_positions = page.evaluate_script("window.__scrolls")

    expect(page.evaluate_script("window.scrollY")).to be_within(2).of(before)
    expect(scroll_positions).to all(be_within(2).of(before))
  end

  it "shows the add button only while participants may set pins" do
    switch_pin_creation("")
    visit page_path(projekt.page.slug, projekt_phase_id: phase.id)

    expect(page).to have_css(bar)
    expect(page).not_to have_css("#footer-content .new-resource-button")

    switch_pin_creation("active")
    visit page_path(projekt.page.slug, projekt_phase_id: phase.id)

    expect(page).to have_css("#footer-content .phase-head--action .new-resource-button", count: 1)
    expect(page).not_to have_css("#{bar} .new-resource-button")
  end
end

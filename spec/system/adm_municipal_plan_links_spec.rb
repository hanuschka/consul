require "rails_helper"

describe "Links of a Vorhaben", type: :system do
  let(:admin) { create(:administrator).user }
  let(:plan) { create(:municipal_plan) }

  before { Setting["process.municipal_plans"] = "active" }

  def add_link(title, given_order, to: plan)
    to.links.create!(title: title, url: "https://example.org/#{title.parameterize}", given_order: given_order)
  end

  def link_cards
    all("[data-nested-field]:not(.d-none)")
  end

  def card_titles
    link_cards.map { |card| card.find("input[name$='[title]']").value }
  end

  def open_links_block
    visit edit_adm_municipal_plans_municipal_plan_path(plan)
    find("summary", text: "Participation & context").click
  end

  def saved_titles
    plan.reload.links.map(&:title)
  end

  describe "in /adm" do
    before { login_as(admin) }

    it "puts a new link on top and saves it there" do
      (1..6).each { |position| add_link("Link #{position}", position) }

      open_links_block
      find("button", text: "Add link").click

      within(link_cards.first) do
        find("input[name$='[title]']").set("Planfeststellungsbeschluss")
        find("input[name$='[url]']").set("https://example.org/beschluss")
      end
      find("button[type=submit]", text: "Save").click

      expect(page).to have_current_path(adm_municipal_plans_municipal_plan_path(plan))
      expect(saved_titles).to eq(["Planfeststellungsbeschluss"] + (1..6).map { |number| "Link #{number}" })
    end

    # Links saved before the order could be set all carry position 0.
    it "puts a new link on top of links that all share one position, keeping theirs as shown" do
      (1..6).each { |number| add_link("Link #{number}", 0) }

      open_links_block
      shown = card_titles
      find("button", text: "Add link").click

      within(link_cards.first) do
        find("input[name$='[title]']").set("Planfeststellungsbeschluss")
        find("input[name$='[url]']").set("https://example.org/beschluss")
      end
      find("button[type=submit]", text: "Save").click

      expect(page).to have_current_path(adm_municipal_plans_municipal_plan_path(plan))
      expect(shown).to eq((1..6).map { |number| "Link #{number}" }.reverse)
      expect(saved_titles).to eq(["Planfeststellungsbeschluss"] + shown)
      expect(plan.links.map(&:given_order)).to eq((1..7).to_a)
    end

    it "moves a link up and down and keeps the order after saving" do
      %w[Erster Zweiter Dritter].each.with_index(1) { |title, position| add_link(title, position) }

      open_links_block
      expect(card_titles).to eq(%w[Erster Zweiter Dritter])

      within(link_cards[2]) { click_button "Move link up" }
      expect(card_titles).to eq(%w[Erster Dritter Zweiter])
      expect(page).to have_css("[aria-live='polite']", text: "Link moved to position 2 of 3", visible: :all)

      within(link_cards[0]) { click_button "Move link down" }
      expect(card_titles).to eq(%w[Dritter Erster Zweiter])

      find("button[type=submit]", text: "Save").click

      expect(page).to have_current_path(adm_municipal_plans_municipal_plan_path(plan))
      expect(saved_titles).to eq(%w[Dritter Erster Zweiter])
    end

    it "offers no move up on the first link and no move down on the last" do
      %w[Erster Zweiter].each.with_index(1) { |title, position| add_link(title, position) }

      open_links_block

      within(link_cards.first) do
        expect(page).to have_button "Move link up", disabled: true
        expect(page).to have_button "Move link down", disabled: false
      end

      within(link_cards.last) do
        expect(page).to have_button "Move link up", disabled: false
        expect(page).to have_button "Move link down", disabled: true
      end
    end

    it "moves a link by keyboard and keeps the focus on an arrow of that link" do
      %w[Erster Zweiter Dritter].each.with_index(1) { |title, position| add_link(title, position) }

      open_links_block
      within(link_cards[1]) { find_button("Move link down").send_keys(:enter) }

      expect(card_titles).to eq(%w[Erster Dritter Zweiter])
      focused = page.evaluate_script("document.activeElement.getAttribute('aria-label')")
      expect(focused).to eq("Move link up")
    end
  end

  it "shows the links on the public page in the order set in /adm" do
    published_plan = create(:municipal_plan, :published)
    add_link("Zweiter", 2, to: published_plan)
    add_link("Erster", 1, to: published_plan)
    add_link("Dritter", 3, to: published_plan)

    visit municipal_plan_path(published_plan)

    expect(find(".municipal-plan-links").text).to match(/Erster.*Zweiter.*Dritter/m)
  end
end

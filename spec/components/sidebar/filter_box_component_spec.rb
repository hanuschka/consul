require "rails_helper"

describe Sidebar::FilterBoxComponent, type: :component do
  def render_box(url: "/proposals", &block)
    with_request_url(url) do
      render_inline(Sidebar::FilterBoxComponent.new, &block)
    end
  end

  def group_labels
    page.all(".filter-box--group .filter-box--label").map(&:text)
  end

  it "renders nothing without a group" do
    render_box

    expect(page).not_to have_css(".filter-box")
  end

  it "renders nothing when every group is empty" do
    render_box do |box|
      box.with_group(title: "Projekte", param_keys: %w[filter_projekt_ids]) { "  " }
    end

    expect(page).not_to have_css(".filter-box")
  end

  it "leaves out empty groups and opens the first one that is shown" do
    render_box do |box|
      box.with_group(title: "Meine Beiträge", param_keys: %w[my_posts_filter]) { "" }
      box.with_group(title: "Projekte", param_keys: %w[filter_projekt_ids]) { "Liste" }
      box.with_group(title: "Gebiet", param_keys: %w[geozone_affiliation]) { "Punkte" }
    end

    expect(group_labels).to eq %w[Projekte Gebiet]
    expect(page).to have_css("details.filter-box--group[open]", count: 1)
    expect(page).to have_css("details[open] .filter-box--label", text: "Projekte")
  end

  it "shows the state of a group on the right" do
    render_box do |box|
      box.with_group(title: "Projekte", param_keys: %w[filter_projekt_ids]) { "Liste" }
      box.with_group(title: "Gebiet", param_keys: %w[geozone_affiliation], summary: "Alle Gebiete") { "Punkte" }
      box.with_group(title: "Themen", param_keys: %w[topics], selected_count: 2) { "Chips" }
    end

    expect(page.all(".filter-box--summary").map { |summary| summary.text.delete_prefix(": ") })
      .to eq [I18n.t("custom.sidebar_filter.box.none"), "Alle Gebiete",
              I18n.t("custom.sidebar_filter.box.selected", count: 2)]
  end

  it "opens every group with a selection" do
    render_box do |box|
      box.with_group(title: "Projekte", param_keys: %w[filter_projekt_ids]) { "Liste" }
      box.with_group(title: "Gebiet", param_keys: %w[geozone_affiliation]) { "Punkte" }
      box.with_group(title: "Themen", param_keys: %w[topics], selected_count: 1) { "Chips" }
    end

    expect(page.all("details[open] .filter-box--label").map(&:text)).to eq %w[Projekte Themen]
  end

  context "with a trailing group" do
    def render_with_trailing(selected_count: 0)
      render_box do |box|
        box.with_group(title: "Meine Beiträge", param_keys: %w[my_posts_filter], trailing: true,
                       selected_count: selected_count) { "Schalter" }
        box.with_group(title: "Projekte", param_keys: %w[filter_projekt_ids]) { "Liste" }
        box.with_group(title: "Gebiet", param_keys: %w[geozone_affiliation]) { "Punkte" }
      end
    end

    it "shows it below the others and opens the first of the others" do
      render_with_trailing

      expect(group_labels).to eq ["Projekte", "Gebiet", "Meine Beiträge"]
      expect(page.all("details[open] .filter-box--label").map(&:text)).to eq %w[Projekte]
    end

    it "opens it once it is in use" do
      render_with_trailing(selected_count: 1)

      expect(page.all("details[open] .filter-box--label").map(&:text)).to eq ["Projekte", "Meine Beiträge"]
    end

    it "keeps it closed even as the only group" do
      render_box do |box|
        box.with_group(title: "Meine Beiträge", param_keys: %w[my_posts_filter], trailing: true) { "Schalter" }
      end

      expect(group_labels).to eq ["Meine Beiträge"]
      expect(page).not_to have_css("details[open]")
    end
  end

  context "without a selection" do
    before do
      render_box do |box|
        box.with_group(title: "Projekte", param_keys: %w[filter_projekt_ids]) { "Liste" }
      end
    end

    it "has no reset link and no count in the title" do
      expect(page).not_to have_css(".filter-box--reset")
      expect(page).not_to have_css(".sidebar-card--title-suffix")
    end

    it "tells screen readers that the list reloads on every choice" do
      expect(page.find("#filter-box-hint", visible: :all).text(:all))
        .to eq I18n.t("custom.sidebar_filter.checkbox.updates_on_change")
    end
  end

  context "with a selection" do
    before do
      render_box(url: "/proposals?order=created_at&search=park&page=3&filter_projekt_ids%5B%5D=2&topics%5B%5D=1") do |box|
        box.with_group(title: "Projekte", param_keys: %w[filter_projekt_ids], selected_count: 1) { "Liste" }
        box.with_group(title: "Themen", param_keys: %w[topics], selected_count: 1) { "Chips" }
      end
    end

    it "counts the selection in the title, shown on small screens" do
      expect(page).to have_css(".sidebar-card--title-suffix", text: "(2)", visible: :all)
    end

    it "resets the filters of its groups and keeps order and search" do
      reset = page.find(".filter-box--reset")

      expect(reset.text).to eq I18n.t("custom.sidebar_filter.box.reset")
      expect(reset["aria-label"]).to eq I18n.t("custom.sidebar_filter.box.reset_label")
      expect(reset["href"]).to eq "/proposals?order=created_at&search=park"
    end
  end

  it "resets to the plain path when only filters were set" do
    render_box(url: "/proposals?my_posts_filter=true&page=2") do |box|
      box.with_group(title: "Meine Beiträge", param_keys: %w[my_posts_filter], selected_count: 1) { "Schalter" }
    end

    expect(page.find(".filter-box--reset")["href"]).to eq "/proposals"
  end

  it "reloads the whole page by default" do
    render_box(url: "/proposals?topics%5B%5D=1") do |box|
      box.with_group(title: "Themen", param_keys: %w[topics], selected_count: 1) { "Chips" }
    end

    expect(page.find(".filter-box--groups")["data-remote-url"]).to be_nil
    expect(page.find(".filter-box--reset")["data-remote-url"]).to be_nil
  end

  context "inside a phase tab" do
    let(:remote_url) { "/15/projekt_phase_footer_tab/1?order=newest&projekt_label_ids%5B%5D=3&page=2" }
    let(:push_url) { "/stadtpark?order=newest&projekt_label_ids%5B%5D=3&projekt_phase_id=1&page=2" }

    def render_tab_box(**addresses)
      with_request_url("/stadtpark") do
        render_inline(Sidebar::FilterBoxComponent.new(**addresses)) do |box|
          box.with_group(title: "Labels", param_keys: %w[projekt_label_ids], selected_count: 1) { "Chips" }
        end
      end
    end

    it "hands both addresses of the list to its controls" do
      render_tab_box(remote_url: remote_url, push_url: push_url)

      groups = page.find(".filter-box--groups")

      expect(groups["data-remote-url"]).to eq remote_url
      expect(groups["data-push-url"]).to eq push_url
    end

    it "resets the tab and the address without the filters of its groups" do
      render_tab_box(remote_url: remote_url, push_url: push_url)

      reset = page.find(".filter-box--reset")

      expect(reset["href"]).to eq "/stadtpark?order=newest&projekt_phase_id=1"
      expect(reset["data-push-url"]).to eq "/stadtpark?order=newest&projekt_phase_id=1"
      expect(reset["data-remote-url"]).to eq "/15/projekt_phase_footer_tab/1?order=newest"
    end

    it "reloads the whole page when one of the two addresses is missing" do
      render_tab_box(remote_url: remote_url)

      expect(page.find(".filter-box--groups")["data-remote-url"]).to be_nil
      expect(page.find(".filter-box--reset")["data-remote-url"]).to be_nil
    end
  end
end

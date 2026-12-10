require "rails_helper"

describe Sidebar::RadioFilterComponent, type: :component do
  let(:options) { [["Aktiv", "active"], ["Archiviert", "archived"]] }

  def filter(**attributes)
    Sidebar::RadioFilterComponent.new(identifier: "status", title: "Status", options: options, **attributes)
  end

  def row_labels
    page.all("li label").map { |label| label.text.strip }
  end

  it "starts with a row that stands for no filter" do
    render_inline(filter)

    expect(row_labels).to eq [I18n.t("custom.sidebar_filter.box.all"), "Aktiv", "Archiviert"]
    expect(page).to have_css("ul[data-identifier='status'][data-all-value='all']")
    expect(page).to have_css("li.label-selected #status_all[checked]")
    expect(page).to have_css("input.js-sidebar-radio-filter[type=radio][name='status']", count: 3)
  end

  it "marks the chosen row and names it for the closed group" do
    component = filter(selected: "archived")
    render_inline(component)

    expect(page).to have_css("li.label-selected", count: 1, text: "Archiviert")
    expect(page).to have_css("#status_archived[checked]")
    expect(component.selected_label).to eq "Archiviert"
    expect(component).to be_active
  end

  it "falls back to the first row for an unknown value" do
    component = filter(selected: "unknown", all_label: "Alle Meldungen", all_value: "0")
    render_inline(component)

    expect(page).to have_css("li.label-selected #status_0[checked]")
    expect(component.selected_label).to eq "Alle Meldungen"
    expect(component).not_to be_active
  end

  it "names further params a choice removes" do
    render_inline(filter(clear: %w[updated_to]))

    expect(page).to have_css("ul[data-clear='updated_to']")
  end

  it "is described by the reload note of the box and has no button" do
    render_inline(filter)

    expect(page).to have_css("fieldset[aria-describedby='filter-box-hint'] legend", text: "Status", visible: :all)
    expect(page).not_to have_css("form, button, input[type=submit]")
  end

  it "renders nothing without options" do
    render_inline(Sidebar::RadioFilterComponent.new(identifier: "status", title: "Status"))

    expect(page).not_to have_css("fieldset, input")
  end

  context "with a last row that opens further fields" do
    it "keeps the fields hidden until the row is chosen" do
      render_inline(filter(extra_label: "Eigener Zeitraum")) { "Von bis" }

      expect(row_labels.last).to eq "Eigener Zeitraum"
      expect(page).to have_css("#status_extra.js-sidebar-radio-reveal[aria-controls='status_extra_panel']")
      expect(page).not_to have_css("#status_extra.js-sidebar-radio-filter")
      expect(page).to have_css("#status_extra_panel[hidden]", text: "Von bis", visible: :all)
      expect(page).to have_css("li.label-selected #status_all[checked]")
    end

    it "shows them and marks only the last row when it is the chosen one" do
      component = filter(selected: "active", extra_label: "Eigener Zeitraum", extra_open: true)
      render_inline(component) { "Von bis" }

      expect(page).to have_css("li.label-selected", count: 1, text: "Eigener Zeitraum")
      expect(page).to have_css("#status_extra[checked]")
      expect(page).not_to have_css("#status_active[checked]")
      expect(page).to have_css("#status_extra_panel:not([hidden])", text: "Von bis")
      expect(component.selected_label).to eq "Eigener Zeitraum"
      expect(component).to be_active
    end
  end
end

require "rails_helper"

describe Sidebar::ChipFilterComponent, type: :component do
  let(:options) { [["Spielen", 1], ["Natur", 2]] }

  def render_chips(**attributes)
    render_inline(Sidebar::ChipFilterComponent.new(identifier: "projekt_label_ids", options: options,
                                                   title: "Labels", id_prefix: "projekt_label", **attributes))
  end

  it "renders each keyword as a labelled checkbox" do
    render_chips

    expect(page).to have_css("label.filter-chip", count: 2)
    expect(page).to have_css("#projekt_label_0.js-sidebar-checkbox-filter[type=checkbox][value='1']")
    expect(page).to have_css("label[for='projekt_label_1'] .filter-chip--text", text: "Natur")
    expect(page).to have_css("fieldset[aria-describedby='filter-box-hint'] legend", text: "Labels", visible: :all)
  end

  it "ticks the selected keywords" do
    render_chips(selected: [2])

    expect(page).to have_css("#projekt_label_1[checked]")
    expect(page).not_to have_css("#projekt_label_0[checked]")
  end

  it "sends several values as a list by default" do
    render_chips

    list = page.find("ul.filter-chips")

    expect(list["data-identifier"]).to eq "projekt_label_ids"
    expect(list["data-join"]).to be_nil
    expect(list["data-single"]).to be_nil
  end

  it "can send one joined value" do
    render_chips(join: ",")

    expect(page).to have_css("ul.filter-chips[data-join=',']")
  end

  it "can allow only one keyword at a time" do
    render_chips(single: true)

    expect(page).to have_css("ul.filter-chips[data-single][data-join=',']")
  end

  context "with symbol and colour from the backend" do
    let(:options) do
      [["Straße", 1, { icon: "road", color: "#aa5500" }], ["Idee", 2, { color: "#00aa55" }], ["Frage", 3, {}]]
    end

    it "shows the symbol in its colour, a dot for a colour alone and nothing otherwise" do
      fragment = render_chips

      icon = fragment.at_css("label[for='projekt_label_0'] i.filter-chip--icon")
      dot = fragment.at_css("label[for='projekt_label_1'] .filter-chip--dot")

      expect(icon["class"]).to include "fa-road"
      expect(icon["style"]).to eq "color:#aa5500"
      expect(icon["aria-hidden"]).to eq "true"
      expect(dot["style"]).to eq "background:#00aa55"
      expect(dot["aria-hidden"]).to eq "true"
      expect(fragment.css("label[for='projekt_label_2'] .filter-chip--icon, " \
                          "label[for='projekt_label_2'] .filter-chip--dot")).to be_empty
    end
  end

  it "renders nothing without options" do
    render_inline(Sidebar::ChipFilterComponent.new(identifier: "projekt_label_ids", options: [],
                                                   title: "Labels", id_prefix: "projekt_label"))

    expect(page).not_to have_css("fieldset, input")
  end
end

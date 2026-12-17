require "rails_helper"

describe Adm::HeaderComponent, type: :component, controller: Adm::BaseController do
  let(:more_levels) { I18n.t("components.adm.header_component.more_levels") }

  def render_header(breadcrumbs, back_button_url: nil)
    render_inline(Adm::HeaderComponent.new(title: "Titel", breadcrumbs: breadcrumbs,
                                           back_button_url: back_button_url))
  end

  def path_of(count)
    Array.new(count) { |index| { name: "Ebene #{index + 1}", url: "/ebene-#{index + 1}" } }
      .tap { |breadcrumbs| breadcrumbs.last.delete(:url) }
  end

  it "marks every entry with its place in the path" do
    render_header(path_of(5))

    roles = page.all(".breadcrumb-list > li[data-breadcrumb-role]")
                .map { |item| item["data-breadcrumb-role"] }

    expect(roles).to eq %w[first middle middle parent current]
  end

  it "offers the collapsible entries in the menu, in order and as links" do
    render_header(path_of(5))

    button = page.find("button.breadcrumb-overflow-button", visible: :all)
    menu = page.find(".breadcrumb-overflow-menu", visible: :all)

    expect(button["aria-label"]).to eq more_levels
    expect(button["aria-expanded"]).to eq "false"
    expect(button["aria-controls"]).to eq menu[:id]
    expect(menu.all("a", visible: :all).map { |link| [link.text, link[:href]] }).to eq [
      ["Ebene 1", "/ebene-1"], ["Ebene 2", "/ebene-2"], ["Ebene 3", "/ebene-3"]
    ]
  end

  it "keeps the menu hidden until the browser decides an entry does not fit" do
    render_header(path_of(5))

    expect(page).to have_css(".breadcrumb-item--overflow[hidden]", visible: :all)
    expect(page).to have_css(".breadcrumb-overflow-menu li[hidden]", count: 3, visible: :all)
  end

  it "has no menu when nothing can be collapsed" do
    render_header(path_of(2))

    expect(page).not_to have_css(".breadcrumb-item--overflow", visible: :all)
  end

  it "puts only list items into the list" do
    render_header(path_of(4), back_button_url: "/zurueck")

    tags = page.native.css(".breadcrumb-list > *").map(&:name).uniq

    expect(tags).to eq ["li"]
  end

  it "names the current page for assistive technology" do
    render_header(path_of(3))

    expect(page).to have_css("li[aria-current='page'][data-breadcrumb-role='current']", text: "Ebene 3")
    label = I18n.t("components.adm.header_component.breadcrumb_label")

    expect(page).to have_css("nav[aria-label='#{label}']")
  end
end

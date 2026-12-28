require "rails_helper"

describe Sidebar::CheckboxFilterComponent, type: :component do
  let(:options) { [["Stadtentwicklung", 1], ["Bildung", 2]] }

  def render_filter(**attributes)
    render_inline(Sidebar::CheckboxFilterComponent.new(identifier: :topics, options: options, title: "Thema",
                                                       id_prefix: "filter_topic", **attributes))
  end

  it "renders one checkbox per option under the identifier" do
    render_filter

    expect(page).to have_css("input[type=checkbox][name='topics[]']", count: 2)
    expect(page).to have_css("#filter_topic_1.js-sidebar-checkbox-filter[value='1']")
    expect(page).to have_css("ul[data-identifier='topics']")
  end

  it "ticks and highlights the selected options" do
    render_filter(selected: ["2"])

    expect(page).to have_css("#filter_topic_2[checked]")
    expect(page).not_to have_css("#filter_topic_1[checked]")
    expect(page).to have_css("li.selected-option", count: 1, text: "Bildung")
  end

  it "is a plain list without a card or a button of its own" do
    render_filter

    expect(page).not_to have_css(".sidebar-card")
    expect(page).not_to have_css("form, button, input[type=submit]")
  end

  it "groups the options in a fieldset described by the reload note of the box" do
    render_filter

    expect(page).to have_css("fieldset[aria-describedby='filter-box-hint'] legend", text: "Thema", visible: :all)
  end

  it "renders nothing after the label of an option without a third element" do
    fragment = render_filter

    expect(fragment.css("rich-tooltip")).to be_empty
    expect(fragment.css("li").map { |item| item["class"] }).to eq ["", ""]
    expect(fragment.css("li").map { |item| item.element_children.map(&:name) }).to eq [["label"], ["label"]]
  end

  context "with a renderable third element on an option" do
    let(:info) { MunicipalPlans::ParticipationInfoComponent.new(kind: "formal") }
    let(:options) { [["formelle Bürgerbeteiligung", "formal", info], ["Bildung", 2]] }

    it "renders it after the label, outside it, and only for that option" do
      fragment = render_filter
      item = fragment.at_css("#filter_topic_formal").ancestors("li").first
      other = fragment.at_css("#filter_topic_2").ancestors("li").first

      expect(item.element_children.map(&:name)).to eq %w[label rich-tooltip]
      expect(item.at_css("label rich-tooltip")).to be_nil
      expect(item.at_css("rich-tooltip > span[role=img]")["aria-label"])
        .to eq I18n.t("custom.municipal_plans.participation_info.formal.label")
      expect(item["class"].split).to eq %w[filter-check-row -with-info]
      expect(other.element_children.map(&:name)).to eq ["label"]
      expect(other["class"]).to eq ""
    end
  end

  it "renders nothing without options" do
    render_inline(Sidebar::CheckboxFilterComponent.new(identifier: :topics, options: [], title: "Thema",
                                                       id_prefix: "filter_topic"))

    expect(page).not_to have_css("fieldset, input")
  end
end

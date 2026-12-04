require "rails_helper"

describe Resources::List::BaseComponent, type: :component do
  it "carries the text the page script says after an exchange of the list, with a place for the number" do
    render_inline(described_class.new)

    label = page.find(".js-resources-list")["data-refreshed-label"]

    expect(label).to eq I18n.t("custom.list_refresh.updated", shown: "{shown}")
    expect(label).to include "{shown}"
  end
end

require "rails_helper"

describe Resources::List::EmptyComponent, type: :component do
  it "says the sentence of the caller instead of the one of its kind" do
    render_inline(described_class.new(kind: :contributions, sentence: "Open from 14 December.", filtered: false))

    expect(page).to have_css(".list-empty--title", exact_text: I18n.t("custom.empty_states.kinds.contributions.title"))
    expect(page).to have_css(".list-empty--text", exact_text: "Open from 14 December.")
  end

  it "shows a calendar while a budget only informs" do
    render_inline(described_class.new(kind: :budget_informing, filtered: false))

    expect(page).to have_css(".list-empty--icon .fas.fa-calendar-alt")
    expect(page).to have_css(".list-empty--title",
                             exact_text: I18n.t("custom.empty_states.kinds.budget_informing.title"))
    expect(page).to have_no_css(".list-empty--text")
  end
end

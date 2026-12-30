require "rails_helper"

describe Resources::RatingComponent, type: :component do
  let(:attributes) do
    { agree_count: 5, disagree_count: 2, agree_url: "/things/1/vote?value=yes",
      disagree_url: "/things/1/vote?value=no" }
  end

  it "puts the notes of a module below the two buttons, inside the area the script watches" do
    render_inline(described_class.new(**attributes)) { "<p class=\"note\">Only residents</p>".html_safe }

    expect(page).to have_css(".supports.-counter.-rating > .dt-support-row.-pair + p.note", text: "Only residents")
    expect(page).to have_css(".dt-support-row.-pair button.dt-rate-button.js-support-button", count: 2)
  end

  it "shows the two counts alone where rating is switched off" do
    render_inline(described_class.new(**attributes, button: false, choice: :agree))

    expect(page).to have_css(".dt-support-row.-pair span.dt-rate-button.-static", count: 2)
    expect(page).to have_css("span.dt-rate-button.-agree.-chosen .dt-rate-button--count[aria-hidden='true']",
                             text: "5")
    expect(page).to have_css("span.dt-rate-button.-disagree .dt-sr",
                             text: I18n.t("custom.shared.rating.disagree_count", count: 2))
    expect(page).not_to have_css("form")
    expect(page).not_to have_css("a")
    expect(page).not_to have_css("button")
  end

  it "opens the sign-in window on the page from both buttons of a visitor without an account" do
    render_inline(described_class.new(**attributes, sign_in_url: "/users/sign_in"))

    expect(page).to have_css(".dt-support-row.-pair a.dt-rate-button.js-auth-window[href='/users/sign_in']",
                             count: 2)
  end
end

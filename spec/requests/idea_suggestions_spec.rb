require "rails_helper"

describe "Similar ideas while the title of a new idea is typed", type: :request do
  before do
    Setting["process.ideas"] = true
    login_as(create(:user, :verified))
  end

  def suggestions_for(text)
    get suggest_ideas_path, params: { search: text }, xhr: true, headers: { "Accept" => "text/html, */*; q=0.01" }

    expect(response).to have_http_status(:ok)

    Capybara.string(response.body)
  end

  it "lists accepted ideas with the same words" do
    idea = create(:idea, :accepted, title: "Shade at the playground")
    create(:idea, title: "Playground without a fence")

    page = suggestions_for("playground")

    expect(page).to have_link(count: 1)
    expect(page).to have_link(idea.title, href: idea_path(idea))
  end

  it "shows nothing without a match" do
    create(:idea, :accepted, title: "Shade at the playground")

    expect(suggestions_for("library")).to have_no_css(".callout")
  end

  it "leads to the list of all matches when there are more than five" do
    create_list(:idea, 6, :accepted, title: "Shade at the playground")
    other = create(:idea, :accepted, title: "Longer opening hours")

    page = suggestions_for("playground")

    expect(page).to have_link(count: 6)
    expect(page).to have_link(href: ideas_path(search: "playground"))

    get ideas_path(search: "playground")

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Shade at the playground")
    expect(response.body).not_to include(other.title)
  end
end

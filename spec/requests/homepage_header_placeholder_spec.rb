require "rails_helper"

describe "Homepage header without a picture", type: :request do
  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
  end

  def header_card(title)
    card = Widget::Card.create!(header: true, title: title)
    image = card.build_image(user: create(:user))
    image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
    image.save!(validate: false)
  end

  let(:page) { Capybara.string(response.body) }

  it "wears the placeholder at every width" do
    get root_path

    expect(page).to have_css(".homepage-image-header > .homepage-image-header--placeholder", count: 1)
    expect(page).to have_no_css(".homepage-image-header--placeholder.-desktop, .homepage-image-header--placeholder.-mobile")
    expect(page).to have_no_css(".homepage-image-header--image")
  end

  it "has no placeholder once a picture is set" do
    header_card("header_large")

    get root_path

    expect(page).to have_css(".homepage-image-header--image")
    expect(page).to have_no_css(".homepage-image-header--placeholder")
  end

  it "keeps the placeholder on the desktop when only phones have a picture" do
    header_card("header_mobile")

    get root_path

    expect(page).to have_css(".homepage-image-header--placeholder.-desktop", count: 1)
    expect(page).to have_no_css(".homepage-image-header--placeholder.-mobile")
  end
end

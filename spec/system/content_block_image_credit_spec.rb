require "rails_helper"

# The credit is kept at the admin image. A content block only stores the address of the picture,
# the label is laid on the picture when the page is shown and never becomes part of the block.
describe "The image credit of an admin image in a content block", type: :system do
  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt, name: "Stadtpark") }
  let(:image) { create(:admin_image, projekt: projekt, credits: "©Stadt Jena", width: 1200, height: 800) }
  let(:plain_image) { create(:admin_image, projekt: projekt, title: "Ohne Nachweis", width: 1200) }
  let(:body) do
    "<p>Text davor</p>" \
      "<p><img class=\"with-credit\" src=\"#{image.content_block_thumb_url}\" style=\"width:100%\"></p>" \
      "<p><img class=\"without-credit\" src=\"#{plain_image.content_block_thumb_url}\"></p>" \
      "<p>Text danach</p>"
  end
  let(:label) { ".content-block-image-credit > .image-credit-label" }
  let(:block_wrapper) { ".js-content-block-wrapper[data-content-block-id='#{block.id}']" }
  let!(:block) { create(:site_customization_content_block, projekt: projekt, body: body) }

  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  def rect_of(selector)
    page.evaluate_script(<<~JS)
      (function() {
        var rect = document.querySelector(#{selector.to_json}).getBoundingClientRect();
        return { left: rect.left, right: rect.right, top: rect.top, bottom: rect.bottom };
      })()
    JS
  end

  it "lies on the picture on a phone and leaves a picture without credit alone" do
    page.driver.browser.manage.window.resize_to(375, 800)

    visit page_path(projekt.page.slug)

    expect(page).to have_css(label, text: "©Stadt Jena", count: 1)
    expect(page).to have_css("img.without-credit")
    expect(page).not_to have_css(".content-block-image-credit img.without-credit")

    picture = rect_of("img.with-credit")
    label = rect_of(".content-block-image-credit > .image-credit-label")

    expect(label["left"]).to be >= picture["left"] - 1
    expect(label["right"]).to be <= picture["right"] + 1
    expect(label["top"]).to be >= picture["top"] - 1
    expect(label["bottom"]).to be <= picture["bottom"] + 1
    expect(page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")).to be true
  end

  it "is not part of the block an editor changes and saves" do
    page.driver.browser.manage.window.resize_to(1280, 800)
    login_as(admin)

    visit page_path(projekt.page.slug)

    wrapper = find(".js-content-block-wrapper[data-content-block-id='#{block.id}']")
    expect(wrapper).to have_css(".content-block-image-credit > .image-credit-label")

    wrapper.hover
    wrapper.find(".js-edit-text-content-block").click
    expect(page).to have_css("#{block_wrapper}.-simple-edit-mode")
    expect(wrapper).not_to have_css(".image-credit-label")
    expect(wrapper).to have_css("p > img.with-credit")

    page.execute_script(
      "arguments[0].querySelector('p').textContent = 'Neuer Text'",
      wrapper.find(".js-content-block[contenteditable='true']")
    )
    wrapper.hover
    wrapper.find(".js-save-content-block").click

    Timeout.timeout(Capybara.default_max_wait_time) do
      sleep 0.1 until block.reload.body.to_s.include?("Neuer Text")
    end

    expect(block.body).not_to include("image-credit")
    expect(block.body).not_to include("©Stadt Jena")
    expect(wrapper).to have_css(".content-block-image-credit > .image-credit-label", text: "©Stadt Jena")

    visit page_path(projekt.page.slug)

    expect(page).to have_content "Neuer Text"
    expect(page).to have_css(label, text: "©Stadt Jena", count: 1)
  end

  it "is back on the picture after an editor cancels" do
    page.driver.browser.manage.window.resize_to(1280, 800)
    login_as(admin)
    saved_at = block.reload.updated_at

    visit page_path(projekt.page.slug)

    wrapper = find(block_wrapper)
    wrapper.hover
    wrapper.find(".js-edit-text-content-block").click
    expect(page).to have_css("#{block_wrapper}.-simple-edit-mode")
    expect(wrapper).not_to have_css(".image-credit-label")

    wrapper.hover
    wrapper.find(".js-cancel-content-block").click

    expect(page).to have_no_css("#{block_wrapper}.-simple-edit-mode")
    expect(wrapper).to have_css(label, text: "©Stadt Jena", count: 1)
    expect(block.reload.updated_at).to eq saved_at
    expect(block.body).not_to include("image-credit")
  end

  it "does not show up in the code editor" do
    page.driver.browser.manage.window.resize_to(1280, 800)
    login_as(admin)

    visit page_path(projekt.page.slug)

    wrapper = find(block_wrapper)
    wrapper.hover
    wrapper.find(".js-content-block-enter-code-edit-mode").click
    expect(wrapper).to have_css(".ace_editor")

    editor = "#{block_wrapper} .ace_editor".to_json
    code = page.evaluate_script("ace.edit(document.querySelector(#{editor})).getValue()")

    expect(code).to include("with-credit")
    expect(code).not_to include("image-credit")
    expect(code).not_to include("©Stadt Jena")

    wrapper.hover
    wrapper.find(".js-save-content-block").click

    expect(page).to have_no_css("#{block_wrapper}.-code-edit-mode")
    expect(wrapper).to have_css(label, text: "©Stadt Jena", count: 1)
    expect(block.reload.body).not_to include("image-credit")
    expect(block.body).to include("with-credit")
  end

  it "is entered once under files and changes on the page" do
    page.driver.browser.manage.window.resize_to(1280, 900)
    login_as(admin)

    visit adm_files_images_path

    card = find(".files-asset-card[data-id='#{image.id}']")
    card.hover
    card.find(".js-files-edit-asset", visible: :all).click

    expect(page).to have_field("files-edit-modal-credits", with: "©Stadt Jena")

    fill_in "files-edit-modal-credits", with: "©Foto: Muster"
    find(".files-edit-modal--save-button").click

    expect(page).to have_css(".files-asset-card[data-id='#{image.id}'][data-credits='©Foto: Muster']")
    expect(image.reload.credits).to eq "©Foto: Muster"

    visit page_path(projekt.page.slug)

    expect(page).to have_css(label, text: "©Foto: Muster", count: 1)
    expect(page).not_to have_content "©Stadt Jena"
  end
end

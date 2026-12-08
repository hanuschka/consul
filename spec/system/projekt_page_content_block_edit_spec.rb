require "rails_helper"

describe "Editing a content block on the projekt page", type: :system do
  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt, name: "Stadtpark") }
  let!(:block) { create(:site_customization_content_block, projekt: projekt, body: "<p>Alter Text</p>") }

  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before do
    page.driver.browser.manage.window.resize_to(1280, 800)
    login_as(admin)
  end

  it "saves the new text from the text edit mode" do
    visit page_path(projekt.page.slug)

    wrapper = find(".js-content-block-wrapper[data-content-block-id='#{block.id}']")
    wrapper.hover
    wrapper.find(".js-edit-text-content-block").click
    expect(page).to have_css(".js-content-block-wrapper.-simple-edit-mode[data-content-block-id='#{block.id}']")

    page.execute_script("arguments[0].innerHTML = '<p>Neuer Text</p>'",
                        wrapper.find(".js-content-block[contenteditable='true']"))
    wrapper.hover
    wrapper.find(".js-save-content-block").click

    Timeout.timeout(Capybara.default_max_wait_time) do
      sleep 0.1 until block.reload.body.to_s.include?("Neuer Text")
    end

    visit page_path(projekt.page.slug)

    expect(page).to have_content "Neuer Text"
  end
end

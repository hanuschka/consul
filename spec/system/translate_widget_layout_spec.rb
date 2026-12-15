require "rails_helper"

describe "Translate widget in the header", type: :system do
  before do
    set_setting("extended_feature.general.enable_google_translate", true)
    login_as(create(:user))
  end

  def visible_widget_width(selector)
    page.evaluate_script(<<~JS)
      (function() {
        var visible = Array.prototype.filter.call(
          document.querySelectorAll("#{selector}"),
          function(element) { return element.offsetParent !== null; }
        );
        return visible.length ? visible[0].getBoundingClientRect().width : null;
      })()
    JS
  end

  it "takes only the width of the language icon before Google Translate is accepted" do
    page.driver.browser.manage.delete_cookie("klaro")
    visit root_path

    expect(page).to have_css(".translate-widget .translate-widget-toggler")

    widget_width = visible_widget_width(".translate-widget")
    icon_width = visible_widget_width(".translate-widget .translate-widget-toggler")

    expect(widget_width).to be_within(2).of(icon_width)
  end

  it "keeps room for the language dropdown once Google Translate is accepted" do
    page.driver.browser.execute_cdp(
      "Page.addScriptToEvaluateOnNewDocument",
      source: "window.google = { translate: { TranslateElement: function() {} } };"
    )
    visit root_path
    page.driver.browser.manage.add_cookie(
      name: "klaro",
      value: CGI.escape({ system: true, google_translate_accepted: true }.to_json)
    )
    visit root_path

    expect(page).to have_css(".google_translate_element", visible: :all)
    expect(visible_widget_width(".translate-widget")).to be >= 140
  end
end

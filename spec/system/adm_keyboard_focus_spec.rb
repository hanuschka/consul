require "rails_helper"

describe "Keyboard focus in /adm", type: :system do
  let(:phase) { create(:proposal_phase, active: true) }

  before { login_as(create(:administrator).user) }

  def outline_of(selector)
    page.evaluate_script("getComputedStyle(document.querySelector('#{selector}')).outlineStyle")
  end

  # Painted, because the browser may name the colour in any notation.
  def outline_rgb_of(selector)
    page.evaluate_script(<<~JS)
      (function() {
        var paint = document.createElement("canvas").getContext("2d");
        paint.fillStyle = getComputedStyle(document.querySelector("#{selector}")).outlineColor;
        paint.fillRect(0, 0, 1, 1);
        return Array.from(paint.getImageData(0, 0, 1, 1).data).slice(0, 3);
      })()
    JS
  end

  def tab_to(selector)
    60.times do
      page.driver.browser.action.send_keys(:tab).perform
      return if page.evaluate_script("document.activeElement.matches('#{selector}')")
    end
    raise "#{selector} cannot be reached with the keyboard"
  end

  def contrast_to_white(rgb)
    channels = rgb.map do |channel|
      value = channel / 255.0
      value <= 0.03928 ? value / 12.92 : ((value + 0.055) / 1.055)**2.4
    end

    1.05 / ((0.2126 * channels[0]) + (0.7152 * channels[1]) + (0.0722 * channels[2]) + 0.05)
  end

  it "frames the hint button, closed and open, but not after a click" do
    visit visibility_adm_projekts_projekt_path(phase.projekt)
    expect(page).to have_css(".adm-hint__toggle[aria-expanded='false']")
    expect(outline_of(".adm-hint__toggle")).to eq("none")

    tab_to(".adm-hint__toggle")
    expect(outline_of(".adm-hint__toggle")).to eq("solid")
    expect(contrast_to_white(outline_rgb_of(".adm-hint__toggle"))).to be >= 3

    page.driver.browser.action.send_keys(:enter).perform
    expect(page).to have_css(".adm-hint__panel--open")
    expect(outline_of(".adm-hint__toggle")).to eq("solid")

    visit visibility_adm_projekts_projekt_path(phase.projekt)
    find(".adm-hint__toggle").click
    expect(page).to have_css(".adm-hint__panel--open")
    expect(outline_of(".adm-hint__toggle")).to eq("none")
  end

  it "frames the arrows beside the tabs and the way back" do
    visit evaluation_adm_projekts_phase_path(phase)
    expect(page).to have_css(".adm-tabs-arrow:not(.hidden)")

    [".breadcrumb-back-button", ".adm-tabs-arrow"].each do |selector|
      tab_to(selector)
      expect(outline_of(selector)).to eq("solid"), "#{selector} has no visible focus"
    end
  end
end

require "rails_helper"

describe Projekts::ContentBlockTemplatesSelectorContentComponent do
  let(:user) { create(:administrator).user }
  let(:rail) { page.find("ul.js-content-block-templates-rail") }

  def selector_text(key, **options)
    I18n.t("custom.projekt.content_block_templates_selector.#{key}", **options)
  end

  def catalogue(section)
    ContentBlockTemplates::Catalogue.call(section: section)
  end

  def render_content(section: "projekt_page", context: "projekt")
    render_inline Projekts::ContentBlockTemplatesSelectorContentComponent.new(
      templates_by_category: catalogue(section),
      context: context
    )
  end

  before { allow(vc_test_controller).to receive(:current_user).and_return(user) }

  it "lists the categories as a vertical tab list" do
    render_content

    expect(rail[:role]).to eq "tablist"
    expect(rail["aria-orientation"]).to eq "vertical"
    expect(rail["aria-label"]).to eq selector_text("rail.label")
    expect(rail).to have_css("li[aria-hidden='true']", text: selector_text("rail.templates"))
    expect(rail).to have_css("li[aria-hidden='true']", text: selector_text("rail.saved"))
  end

  it "names the categories in German with the number of templates" do
    render_content

    basics = rail.find("a[role='tab']", text: selector_text("categories.1"))

    expect(basics).to have_css(".custom-content-block-templates-selector--tab-count", exact_text: "9")
    expect(rail).to have_no_css("a[role='tab']", text: "Basis")
    expect(rail).to have_no_css("a[role='tab']", text: "Newsletter")
    expect(rail).to have_no_css("a[role='tab']", text: selector_text("categories.10"))
  end

  it "makes only the first category active and reachable by tab" do
    render_content

    tabs = rail.all("a[role='tab']")

    expect(tabs.first["aria-selected"]).to eq "true"
    expect(tabs.first[:tabindex]).to eq "0"
    expect(tabs.drop(1).map { |tab| tab[:tabindex] }.uniq).to eq ["-1"]
    expect(tabs.drop(1).map { |tab| tab["aria-selected"] }.uniq).to eq ["false"]
  end

  it "connects every tab with its panel" do
    render_content

    rail.all("a[role='tab']").to_a.each do |tab|
      panel = page.find(tab[:href], visible: :all)

      expect(tab["aria-controls"]).to eq panel[:id]
      expect(panel[:role]).to eq "tabpanel"
      expect(panel["aria-labelledby"]).to eq tab[:id]
    end
  end

  it "shows the templates of a category as named tiles" do
    render_content

    panel = page.find("#contentBlockSelectorTab--basis")

    expect(panel).to have_css(".custom-content-template--grid .custom-content-template--item",
                              count: 9)
    expect(panel).to have_css(".custom-content-template--name",
                              exact_text: selector_text("template_names.25"))
  end

  it "opens on the sidebar templates in the sidebar and footer" do
    render_content(section: "sidebar_and_footer")

    expect(rail.first("a[role='tab']")).to have_text selector_text("categories.10")
  end

  it "lists the email defaults first in the newsletter" do
    render_content(section: "newsletter_email", context: "newsletter")

    first_tab = rail.first("a[role='tab']")
    defaults = page.find("#contentBlockSelectorTab--emailDefaults")

    defaults_name = I18n.t("custom.newsletters.content_block_templates_selector.tabs.email_defaults")

    expect(first_tab).to have_text defaults_name
    expect(first_tab["aria-selected"]).to eq "true"
    expect(defaults).to have_css(".custom-content-template--item", count: 6)
    expect(defaults).to have_css(".custom-content-template--name", exact_text: "Text with heading")
  end

  it "lists the projekts any visitor can open in the newsletter" do
    create(:projekt, name: "Spielplatz am Markt")
    create(:projekt, :deactivated, name: "Radweg Nord")

    render_content(section: "newsletter_email", context: "newsletter")

    projekts_name = I18n.t("custom.newsletters.content_block_templates_selector.tabs.projekts")
    projekts = page.find("#contentBlockSelectorTab--newsletterProjekts")

    expect(rail).to have_css("a[role='tab']", text: projekts_name)
    expect(projekts).to have_css(".js-add-projekt-content-block", text: "Spielplatz am Markt")
    expect(projekts).to have_no_text "Radweg Nord"
  end

  it "keeps the saved blocks with their forms and counts" do
    create(:saved_content_block, content: "<p>Shared</p>")
    create(:saved_content_block, content: "<p>Mine</p>", user: user)
    create(:saved_content_block, content: "<p>Someone else</p>", user: create(:user))

    render_content

    global_panel = page.find("#contentBlockSelectorTab--globalContentBlocks", visible: :all)
    user_panel = page.find("#contentBlockSelectorTab--userContentBlocks", visible: :all)

    section = ".js-show-content-block-templates-section[data-saved-content-block-type='%s']"

    expect(global_panel).to have_css(format(section, "global"), visible: :all)
    expect(user_panel).to have_css(format(section, "user"), visible: :all)
    expect(global_panel).to have_css(".js-saved-content-blocks-list .js-saved-content-block-item",
                                     count: 1, visible: :all)
    expect(user_panel).to have_css(".js-saved-content-blocks-list .js-saved-content-block-item",
                                   count: 1, visible: :all)
    expect(user_panel).to have_no_text("Someone else")

    saved_tab = rail.find("a[href='#contentBlockSelectorTab--userContentBlocks']")
    expect(saved_tab).to have_css(".custom-content-block-templates-selector--tab-count", exact_text: "1")
  end

  it "says when no block is saved yet" do
    render_content

    user_panel = page.find("#contentBlockSelectorTab--userContentBlocks", visible: :all)

    expect(user_panel).to have_css(".saved-content-blocks-empty",
                                   exact_text: selector_text("saved_content_blocks.empty"), visible: :all)
  end
end

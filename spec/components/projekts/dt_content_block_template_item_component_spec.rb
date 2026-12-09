require "rails_helper"

describe Projekts::DtContentBlockTemplateItemComponent do
  let(:template) do
    {
      "id" => 25,
      "name" => "text-heading",
      "hidden" => false,
      "hidden_until" => nil,
      "content" => "<h2>Heading</h2><iframe src=\"https://example.org/embed\"></iframe>"
    }
  end
  let(:tile) { page.find(".custom-content-template--item") }

  def selector_text(key, **options)
    I18n.t("custom.projekt.content_block_templates_selector.#{key}", **options)
  end

  it "shows the template under its translated name" do
    render_inline Projekts::DtContentBlockTemplateItemComponent.new(template: template)

    name = selector_text("template_names.25")

    expect(tile["data-content-block-name"]).to eq "text-heading"
    expect(tile["data-dt-template-id"]).to eq "25"
    expect(tile).to have_css(".custom-content-template--name", exact_text: name)
    expect(tile).to have_button(selector_text("insert_template", name: name))
  end

  it "falls back to the catalogue name for a template without a translation" do
    untranslated = template.merge("id" => 9999)
    render_inline Projekts::DtContentBlockTemplateItemComponent.new(template: untranslated)

    expect(tile).to have_css(".custom-content-template--name", exact_text: "text-heading")
  end

  it "keeps the insert hook around the template content" do
    render_inline Projekts::DtContentBlockTemplateItemComponent.new(template: template)

    expect(tile).to have_css(".js-add-new-content-block .js-content-block-template-content h2",
                             text: "Heading")
    expect(tile).to have_css(".js-add-new-content-block .custom-content-template--pick")
  end

  it "makes the preview inert and holds back its iframes" do
    render_inline Projekts::DtContentBlockTemplateItemComponent.new(template: template)

    expect(tile).to have_css(".custom-content-template--frame[inert]")
    expect(tile).to have_css("iframe.js-template-preview-iframe[data-preview-src='https://example.org/embed']")
    expect(tile).to have_no_css("iframe[src]")
  end

  it "names the copy button" do
    render_inline Projekts::DtContentBlockTemplateItemComponent.new(template: template)

    label = I18n.t("custom.studio.copy_template.title")

    expect(tile).to have_css("button.js-copy-content-block-template[aria-label='#{label}']")
  end

  it "marks a hidden template" do
    hidden = template.merge("hidden" => true)
    render_inline Projekts::DtContentBlockTemplateItemComponent.new(template: hidden)

    expect(tile).to have_css(".custom-content-template--badge.-hidden",
                             text: selector_text("visibility.hidden"))
  end

  it "marks a template hidden until a date" do
    date = 1.month.from_now.to_date
    render_inline Projekts::DtContentBlockTemplateItemComponent.new(
      template: template.merge("hidden_until" => date.iso8601)
    )

    text = selector_text("visibility.hidden_until", date: I18n.l(date, format: :long))

    expect(tile).to have_css(".custom-content-template--badge.-hidden-until", text: text)
  end
end

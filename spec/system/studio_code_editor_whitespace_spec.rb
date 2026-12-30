require "rails_helper"

# The studio code editor shows a content block re-indented. Opening a block there and saving it
# unchanged must not change how it looks: the editor may only move whitespace that is already
# there onto a new line, never add whitespace between a link and the punctuation after it or
# between two elements placed side by side.
describe "Opening and saving a content block in the studio code editor", type: :system do
  let(:admin) { create(:administrator).user }
  let(:projekt) { create(:projekt, name: "Stadtpark") }
  let(:body) do
    '<p class="js-sentence">Lesen Sie die <a href="#">Anleitung</a>.</p>' \
      '<div style="width:600px;">' \
      '<span class="js-side-text" style="display:inline-block;width:calc(100% - 12rem);">Text</span>' \
      '<p class="js-side-button" style="display:inline-block;width:12rem;margin:0;">Knopf</p>' \
      "</div>"
  end
  let!(:block) { create(:site_customization_content_block, projekt: projekt, body: body) }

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

  def wait_for_requests
    Timeout.timeout(Capybara.default_max_wait_time) do
      sleep 0.05 until page.evaluate_script("jQuery.active").zero?
    end
  end

  def open_and_save_in_code_editor
    wrapper = find(".js-content-block-wrapper[data-content-block-id='#{block.id}']")
    wrapper.hover
    wrapper.find(".js-content-block-enter-code-edit-mode").click
    expect(wrapper).to have_css(".ace_editor")
    expect(wrapper[:class]).to include("-code-edit-mode")

    wrapper.hover
    wrapper.find(".js-save-content-block").click
    expect(page).to have_no_css(".js-content-block-wrapper.-code-edit-mode")
    wait_for_requests
  end

  # Whitespace that was there may get a different indentation, but none may appear or vanish.
  def collapse_whitespace(html)
    html.gsub(/[ \t\n\r\f]+/, " ").strip
  end

  def gap_before_period
    page.evaluate_script(<<~JS)
      (() => {
        const link = document.querySelector(".js-sentence a");
        const text = link.nextSibling;
        const index = text.data.indexOf(".");
        const period = document.createRange();
        period.setStart(text, index);
        period.setEnd(text, index + 1);
        return period.getBoundingClientRect().left - link.getBoundingClientRect().right;
      })()
    JS
  end

  def side_by_side_offset
    page.evaluate_script(<<~JS)
      document.querySelector(".js-side-button").getBoundingClientRect().top -
        document.querySelector(".js-side-text").getBoundingClientRect().top
    JS
  end

  it "keeps the body and the look of the block unchanged" do
    stored_body = block.reload.body

    visit page_path(projekt.page.slug)
    expect(gap_before_period).to be < 1
    expect(side_by_side_offset).to eq 0

    open_and_save_in_code_editor

    expect(collapse_whitespace(block.reload.body)).to eq collapse_whitespace(stored_body)

    visit page_path(projekt.page.slug)
    expect(page).to have_css(".js-sentence", text: "Lesen Sie die Anleitung.")
    expect(gap_before_period).to be < 1
    expect(side_by_side_offset).to eq 0
  end

  describe "the indentation shown in the editor" do
    def format_html(html)
      page.evaluate_script("App.Studio.utils.formatHTML(arguments[0])", html)
    end

    # The editor always gets the HTML as the browser serializes it (data-accordion="" and so on).
    def serialize_html(html)
      page.evaluate_script(<<~JS, html)
        (function(html) {
          const template = document.createElement("template");
          template.innerHTML = html;
          return template.innerHTML;
        })(arguments[0])
      JS
    end

    let(:accordion) do
      <<~HTML
        <ul class="accordion" data-accordion data-allow-all-closed="true">
          <li class="accordion-item" data-accordion-item>
            <a href="#" class="accordion-title">Wann beginnt die <strong>Beteiligung</strong>?</a>
            <div class="accordion-content" data-tab-content>
              <p>Am 1.&nbsp;März, siehe <a href="#termine">Termine</a>.</p>
            </div>
          </li>
        </ul>
      HTML
    end

    let(:list_and_button) do
      <<~HTML
        <h2>Ablauf</h2>
        <ol><li>Idee einreichen</li><li>Abstimmen</li></ol>
        <p><a class="button" href="#">Mitmachen</a><a class="button hollow" href="#">Mehr</a></p>
      HTML
    end

    before { visit page_path(projekt.page.slug) }

    it "adds no whitespace and removes none" do
      [body, accordion, list_and_button].map { |html| serialize_html(html) }.each do |html|
        expect(collapse_whitespace(format_html(html))).to eq collapse_whitespace(html)
      end
    end

    it "keeps elements without whitespace between them on one line" do
      expect(format_html(body)).to eq body
    end

    it "indents the lines of a block by its nesting" do
      expect(format_html("<div>\n<p>Erster   Absatz</p>\n    <p>Zweiter <b>Absatz</b></p>\n</div>")).to eq(
        "<div>\n  <p>Erster   Absatz</p>\n  <p>Zweiter <b>Absatz</b></p>\n</div>"
      )
    end

    it "leaves preformatted text and non-breaking spaces as they are" do
      html = "<div>\n<pre>  eins\n    zwei</pre>\n<p>1.&nbsp;März</p>\n</div>"

      expect(format_html(html)).to eq "<div>\n  <pre>  eins\n    zwei</pre>\n  <p>1.&nbsp;März</p>\n</div>"
    end
  end
end

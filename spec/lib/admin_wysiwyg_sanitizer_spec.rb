require "rails_helper"

describe AdminWYSIWYGSanitizer do
  describe "JS mirror in studio/utils/htmlUtils.js" do
    let(:js_allowlist) do
      Rails.root
        .join("app/assets/javascripts/studio/utils/htmlUtils.js")
        .read[/ADMIN_WYSIWYG_ALLOWLIST = \{(.*?)\n\};/m, 1]
    end

    def js_list(key)
      js_allowlist[/#{key}: \[(.*?)\]/m, 1].scan(/"([^"]+)"/).flatten.uniq
    end

    it "allows the same tags" do
      expect(js_list("allowedTags")).to match_array(described_class.new.allowed_tags.uniq)
    end

    it "allows the same attributes" do
      expect(js_list("allowedAttributes")).to match_array(described_class.new.allowed_attributes.uniq)
    end
  end

  describe "a block copied in the studio" do
    subject(:sanitizer) { described_class.new }

    let(:sanitized) { sanitizer.sanitize(copied_content_block_html) }

    it "keeps its styles" do
      copied_content_block_styles.each do |declaration|
        expect(sanitized).to include(declaration)
      end
    end

    it "keeps the attributes added while it was displayed" do
      expect(sanitized).to include('aria-expanded="false"')
      expect(sanitized).to include('rel="noopener noreferrer"')
    end

    it "is not reported as stripped" do
      expect(sanitizer.stripped?(copied_content_block_html, sanitized)).to be false
    end
  end

  describe "the shipped content block templates" do
    subject(:sanitizer) { described_class.new }

    it "are not reported as stripped" do
      templates = Rails.root.glob("app/views/custom/projekts/dt_content_block_templates/*/*.html")

      reported = templates.select do |template|
        html = Nokogiri::HTML::DocumentFragment.parse(template.read).to_html

        sanitizer.stripped?(html, sanitizer.sanitize(html))
      end

      expect(templates).not_to be_empty
      expect(reported.map(&:basename).map(&:to_s)).to be_empty
    end

    it "keep their gallery and image attributes" do
      html = '<a href="https://example.org/a.jpg" class="glightbox" data-gallery="g1">' \
             '<img referrerpolicy="no-referrer" loading="lazy" data-studio-resize="true" ' \
             'src="https://example.org/a.jpg" alt=""></a>'

      sanitized = sanitizer.sanitize(html)

      expect(sanitized).to include('data-gallery="g1"')
      expect(sanitized).to include('referrerpolicy="no-referrer"')
      expect(sanitized).to include('loading="lazy"')
      expect(sanitized).to include('data-studio-resize="true"')
    end
  end
end

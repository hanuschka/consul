# frozen_string_literal: true

# A page of the administration without a project, such as the terms of use, the privacy
# notice, the accessibility statement or the imprint (decided 06.12.2026, galerie/rechtsseiten):
# the text in a white card, with a table of contents from its sections once it has
# MIN_SECTIONS of them (beside the card on a desktop, a list to open above it on a phone),
# and a small print button at the top when the page asks for one.
#
#   render Pages::InfoPageComponent.new(custom_page) do
#     ...what belongs below the text, e.g. the form to report a barrier...
#   end
#
# The text stays what the administration wrote: the component only sets a heading of the
# first level one level lower (the page already has its title), gives the sections an
# anchor and lets a wide table scroll sideways. A page without text shows the empty card.
class Pages::InfoPageComponent < ApplicationComponent
  MIN_SECTIONS = 3
  SECTION_NUMBER = /\A\s*\d+(\.\d+)*\.?\s+/

  Section = Struct.new(:id, :title)

  def initialize(page)
    @page = page
  end

  def empty?
    fragment.text.strip.empty? && fragment.css("img, iframe, table, video, embed, object").empty?
  end

  def print?
    @page.print_content_flag && !empty?
  end

  def toc?
    sections.size >= MIN_SECTIONS
  end

  def sections
    fragment
    @sections
  end

  def body
    helpers.auto_link_already_sanitized_html(fragment.to_html.html_safe)
  end

  private

    def fragment
      @fragment ||= begin
        node = Nokogiri::HTML5.fragment(AdminWYSIWYGSanitizer.new.sanitize(@page.content.to_s))
        lower_first_level_headings(node)
        @sections = anchor_sections(node)
        wrap_tables(node)
        node
      end
    end

    # The page title is the only heading of the first level. A heading of the first level in
    # the text becomes one of the second; when it opens the text it repeats the title
    # (e.g. "Datenschutzerklärung" below "Datenschutzbestimmungen") and gets no entry in
    # the table of contents.
    def lower_first_level_headings(node)
      node.css("h1").each do |heading|
        heading.name = "h2"
        heading["data-info-page-title"] = "true" if opening?(heading)
      end
    end

    def opening?(heading)
      heading.xpath("preceding::text()[normalize-space()]").empty? &&
        heading.ancestors.none? { |a| a.respond_to?(:name) && a.name == "table" }
    end

    def anchor_sections(node)
      used = []

      node.css("h2").filter_map do |heading|
        repeated_title = heading.delete("data-info-page-title")
        title = heading.text.squish
        next if repeated_title || title.blank?

        heading["id"] = unique_id(title, used) if heading["id"].blank?
        used << heading["id"]
        Section.new(heading["id"], title.sub(SECTION_NUMBER, ""))
      end
    end

    def unique_id(title, used)
      base = "abschnitt-#{title.sub(SECTION_NUMBER, "").parameterize.presence || "teil"}"
      id = base
      number = 1
      id = "#{base}-#{number += 1}" while used.include?(id)
      id
    end

    # A table keeps its width and scrolls sideways in its own frame on a narrow screen. The
    # frame can take the focus, so the keyboard scrolls it as well.
    def wrap_tables(node)
      node.css("table").each do |table|
        frame = Nokogiri::XML::Node.new("div", node.document)
        frame["class"] = "dt-info-page--table"
        frame["tabindex"] = "0"
        frame["role"] = "region"
        frame["aria-label"] = table.at_css("caption")&.text&.squish.presence || t("custom.info_pages.table")
        table.replace(frame)
        frame.add_child(table)
      end
    end
end

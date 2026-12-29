# One text block of the projekt page. Its texts are addressed by their position
# in the template ("block.3.12"), counted before anything is left out, so an id
# keeps its meaning whichever phases are part of the projekt.
class ProjektTemplate::ContentBlock
  PHASE_ATTRIBUTE = "data-template-phase".freeze

  attr_reader :number

  def initialize(number:, html:)
    @number = number
    @html = html
  end

  # The texts that are part of the projekt, by id, marks included.
  def texts(removed_phases: [])
    fragment = parse
    texts = text_nodes(fragment)
    remove_phases(fragment, removed_phases)

    texts.select { |_id, node| attached?(node, fragment) }.transform_values { |node| node.text.strip }
  end

  # Yields the id and the text of every text, and nil and the address of every
  # link; what the block returns takes its place. Empty once no element is left.
  def render(removed_phases: [])
    fragment = parse

    text_nodes(fragment).each do |id, node|
      text = node.text
      node.content = "#{text[/\A\s*/]}#{yield(id, text.strip)}#{text[/\s*\z/]}"
    end
    fragment.css("[href]").each do |link|
      link["href"] = yield(nil, link["href"])
    end

    remove_phases(fragment, removed_phases)
    remove_phase_marks(fragment)

    fragment.to_html.strip
  end

  private

    attr_reader :html

    # The HTML5 parser, because it writes an address back the way it was. The
    # older one escapes the braces and brackets the marks are made of.
    def parse
      Nokogiri::HTML5.fragment(html)
    end

    def text_nodes(fragment)
      nodes = []
      fragment.traverse { |node| nodes << node if node.text? && node.text.present? }

      nodes.each.with_index(1).to_h { |node, position| ["block.#{number}.#{position}", node] }
    end

    def remove_phases(fragment, removed_phases)
      fragment.css("[#{PHASE_ATTRIBUTE}]").each do |element|
        phases = element[PHASE_ATTRIBUTE].split
        element.remove if (phases - removed_phases).empty?
      end
    end

    # A span that only carries the mark goes, everything else stays an element.
    def remove_phase_marks(fragment)
      fragment.css("[#{PHASE_ATTRIBUTE}]").each do |element|
        element.delete(PHASE_ATTRIBUTE)
        element.replace(element.children) if element.name == "span" && element.attributes.empty?
      end
    end

    def attached?(node, fragment)
      node.ancestors.last == fragment
    end
end

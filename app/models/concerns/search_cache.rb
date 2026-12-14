module SearchCache
  extend ActiveSupport::Concern

  BLOCK_ELEMENT_SELECTOR = %w[
    address article aside blockquote br caption dd details div dl dt fieldset
    figcaption figure footer form h1 h2 h3 h4 h5 h6 header hr li main nav ol p
    pre section summary table tbody td tfoot th thead tr ul
  ].join(", ").freeze

  included do
    after_save :calculate_tsvector
  end

  def calculate_tsvector
    texts = searchable_texts
    tsv_sql = texts.map { |text, weight| set_tsvector(text, weight) }.join(" || ")
    search_text = texts.map(&:first).join(" ")

    self.class.unscoped.where(id: id).update_all(
      "tsv = (#{tsv_sql.presence || "NULL"}), search_text = lower(unaccent(#{quote(search_text)}))"
    )
  end

  private

    def searchable_texts
      searchable_values
        .select { |value, _| value.present? }
        .map { |value, weight| [strip_html(value), weight] }
        .select { |text, _| text.present? }
    end

    def set_tsvector(text, weight)
      dict = quote(SearchDictionarySelector.call)
      "setweight(to_tsvector(#{dict}, unaccent(#{quote(text)})), #{quote(weight)})"
    end

    def quote(value)
      ActiveRecord::Base.connection.quote(value)
    end

    def strip_html(value)
      fragment = Nokogiri::HTML5.fragment(value.to_s)
      fragment.css("script, style").each(&:remove)

      fragment.css(BLOCK_ELEMENT_SELECTOR).each do |element|
        element.add_previous_sibling(Nokogiri::XML::Text.new(" ", fragment.document))
        element.add_next_sibling(Nokogiri::XML::Text.new(" ", fragment.document))
      end

      fragment.text.squish
    end
end

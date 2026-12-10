class Adm::AttributeEditors::StringComponent < Adm::AttributeEditorComponent
  def initialize(record, attribute, **options)
    @record = record
    @attribute = attribute
    @options = options
  end

  def aria_attributes
    attrs = {}
    attrs[:labelledby] = @options[:labelledby] if @options[:labelledby].present?
    describedby = [@options[:describedby].presence, (max_length_hint_id if max_length)].compact
    attrs[:describedby] = describedby.join(" ") if describedby.any?
    attrs
  end

  # The form builder replaces an `aria:` hash with its own, so the attributes go
  # in as plain `aria-*` keys.
  def input_aria_attributes
    attrs = aria_attributes
    if invalid?
      attrs = attrs.merge(invalid: true, describedby: [error_id, attrs[:describedby]].compact.join(" "))
    end

    attrs.transform_keys { |key| :"aria-#{key}" }
  end

  def invalid?
    @record.errors[@attribute].any?
  end

  def error_message
    @record.errors[@attribute].to_sentence
  end

  def error_id
    return "" if !invalid?

    "#{dom_id(@record)}_#{@attribute}_error"
  end
end

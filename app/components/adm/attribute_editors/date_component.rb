class Adm::AttributeEditors::DateComponent < Adm::AttributeEditorComponent
  def initialize(record, attribute, **options)
    @record = record
    @attribute = attribute
    @options = options
  end

  def aria_attributes
    attrs = {}
    attrs[:labelledby] = @options[:labelledby] if @options[:labelledby].present?
    attrs[:describedby] = @options[:describedby] if @options[:describedby].present?
    attrs
  end

  # The form builder replaces an `aria:` hash with its own, so the attributes go
  # in as plain `aria-*` keys.
  def input_aria_attributes
    aria_attributes.transform_keys { |key| :"aria-#{key}" }
  end
end

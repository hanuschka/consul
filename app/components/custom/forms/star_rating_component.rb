class Forms::StarRatingComponent < ApplicationComponent
  def initialize(f:, attribute:, scale: 5)
    @f = f
    @attribute = attribute
    @scale = scale
  end

  private

    def option_id(value)
      "star_#{@attribute}_#{value}"
    end
end

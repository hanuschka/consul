# A flash value may be a String or an Array: a list with more than one entry
# shows its first entry as a heading line and the others as a list (missing
# translations, refused texts).
class Kern::FlashComponent < ApplicationComponent
  def initialize(flash:)
    @flash = flash
  end

  private

    def messages
      @flash.map do |type, message|
        lines = Array(message)
        { type: type.to_s, message: (lines.size > 1 ? lines.first : lines.first.to_s),
          items: lines.drop(1), variant: variant_for(type) }
      end
    end

    def variant_for(type)
      case type.to_s
      when "notice" then "success"
      when "alert"  then "danger"
      else "info"
      end
    end

    def flash_icon(variant)
      case variant.to_s
      when "success" then "check_circle"
      when "danger"  then "error"
      when "info"    then "info"
      else "info"
      end
    end
end

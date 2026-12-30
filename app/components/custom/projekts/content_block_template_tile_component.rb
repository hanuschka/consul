# One tile of the template selector: a scaled-down live preview, the name
# below and the tools beside it. A button laid over the tile inserts the
# block; the preview itself is inert, so its links and buttons are neither
# clickable nor reachable by keyboard.
#
# The insert hook (.js-add-new-content-block) stays on the element around the
# preview, because Crud reads the template from inside the clicked element.
class Projekts::ContentBlockTemplateTileComponent < ApplicationComponent
  Badge = Struct.new(:modifier, :icon, :text)

  renders_many :actions

  def initialize(name: nil, data: {}, badges: [])
    @name = name
    @data = data
    @badges = badges
  end

  private

    attr_reader :name, :data, :badges

    def item_classes
      ["custom-content-template--item", ("-unnamed" if name.blank?)].compact.join(" ")
    end

    def selector_text(key, **options)
      t("custom.projekt.content_block_templates_selector.#{key}", **options)
    end

    def pick_label
      return selector_text("insert_template", name: name) if name.present?

      selector_text("insert_block")
    end
end

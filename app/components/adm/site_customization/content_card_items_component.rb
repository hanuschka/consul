# frozen_string_literal: true

# The entries of one system tile as a list an admin puts in order: by drag and drop, or with
# the two arrow buttons of a row for everyone who works without a mouse.
class Adm::SiteCustomization::ContentCardItemsComponent < ApplicationComponent
  LOCALE_SCOPE = "adm.site_customization.content_cards.item_order"
  FRAME_ID = "item-order-list"

  def initialize(content_card, items:, moved_item_id: nil, moved_direction: nil)
    @content_card = content_card
    @items = items
    @moved_item_id = moved_item_id
    @moved_direction = moved_direction
  end

  private

    # The polls tile shows every running poll, the other tiles only as many as their limit.
    def shown_count
      return if @content_card.kind == "current_polls"

      @content_card.settings["limit"].to_i
    end

    # What tells two entries with similar titles apart: the day of an event, the project a
    # poll or an event belongs to, the parent of a sub-project.
    def details(item)
      case item
      when ProjektEvent
        [l(item.datetime, format: :long), item.projekt_phase&.projekt&.title]
      when Poll
        [item.projekt_phase&.projekt&.title]
      when Projekt
        [item.parent&.title]
      else
        []
      end.compact_blank.join(" · ")
    end

    def first?(index)
      index.zero?
    end

    def last?(index)
      index == @items.size - 1
    end

    # After a move by keyboard the focus returns to the button that was pressed, so the same
    # entry can be moved on. At the end of the list that button is gone and its counterpart
    # takes the focus.
    def autofocus?(item, index, direction)
      return false if item.id != @moved_item_id

      pressed = @moved_direction == "down" ? :down : :up
      pressed = :down if pressed == :up && first?(index)
      pressed = :up if pressed == :down && last?(index)

      pressed == direction
    end

    def scoped_t(key, **options)
      t("#{LOCALE_SCOPE}.#{key}", **options)
    end
end

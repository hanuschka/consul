# frozen_string_literal: true

# An event in the lists of the new design (/events, the projekt footer). Everything beyond
# when, where and a first glance (the whole description, the weblink, the language, the
# single offers for accessibility, the registration) is on the page of the event.
class Projekts::ProjektEvents::ListItemNewComponent < ApplicationComponent
  TEASER_LENGTH = 240

  delegate :current_user, to: :helpers

  attr_reader :projekt_event

  # heading_level: 3 where a heading of the month stands above the cards (the list of all events)
  def initialize(projekt_event:, show_projekt_link: false, heading_level: 2)
    @projekt_event = projekt_event
    @show_projekt_link = show_projekt_link
    @heading_level = heading_level
  end

  private

    def heading_tag
      "h#{@heading_level}"
    end

    def status
      @status ||= Projekts::ProjektEvents::StatusComponent.new(projekt_event: projekt_event)
    end

    # The picture of the card, in the order of every tile and of the page of the event
    # (ResourcePage::SheetComponent): the photo of the event, else the picture of its project.
    # Nil leaves the pattern of the module with its symbol.
    def picture
      return @picture if defined?(@picture)

      @picture = helpers.projekt_event_picture(projekt_event)
    end

    def image?
      picture.present?
    end

    def past?
      helpers.projekt_event_ended?(projekt_event)
    end

    # Whether the event names any offer for accessibility; which ones, the page says.
    def accessible?
      Projekts::ProjektEvents::AccessibilityComponent::FLAGS.keys.any? do |flag|
        projekt_event.public_send(flag)
      end
    end

    BLOCK_END = %r{<br\s*/?>|</(?:p|div|li|h[1-6]|blockquote|tr)>}i

    # The description as plain text, a space after each block so that paragraphs do not run
    # into one word; the card shows two lines of it.
    def teaser
      @teaser ||= begin
        html = projekt_event.description.to_s.gsub(BLOCK_END) { |tag| "#{tag} " }
        Nokogiri::HTML5.fragment(html).text.squish.truncate(TEASER_LENGTH, separator: " ")
      end
    end
end

# frozen_string_literal: true

# What an event offers for accessibility and in which language it is held: a line each with
# a sign in front. Nothing where the event names neither.
class Projekts::ProjektEvents::AccessibilityComponent < ApplicationComponent
  FLAGS = {
    wheelchair_accessible: "fas fa-wheelchair",
    accessible_toilet: "fas fa-toilet",
    disabled_parking_nearby: "fas fa-parking",
    tactile_guidance_systems: "fas fa-walking",
    induction_loop_available: "fas fa-volume-up",
    assistance_dogs_welcome: "fas fa-dog",
    sign_language_interpreter: "fas fa-sign-language"
  }.freeze

  attr_reader :projekt_event

  def initialize(projekt_event:)
    @projekt_event = projekt_event
  end

  def render?
    language? || offers.any?
  end

  # A section of the sheet of the event below its text.
  def call
    render ResourcePage::SectionComponent.new(title: title, html_class: "dt-event-access-section") do
      tag.ul(class: "dt-event-access") do
        safe_join(lines.map do |icon, text|
          tag.li { safe_join([tag.i(class: icon, aria: { hidden: true }), tag.span(text)]) }
        end)
      end
    end
  end

  private

    # The heading names only what the list holds.
    def title
      if language? && offers.any?
        t("custom.projekt_events.show.access.title_both")
      elsif offers.any?
        t("custom.projekt_events.show.access.title_access")
      else
        t("custom.projekt_events.show.access.title_language")
      end
    end

    def language?
      projekt_event.language.present?
    end

    def offers
      @offers ||= FLAGS.select { |flag, _| projekt_event.public_send(flag) }
    end

    def lines
      list = offers.map { |flag, icon| [icon, ProjektEvent.human_attribute_name(flag)] }
      if language?
        list.unshift(["fas fa-language",
                      "#{ProjektEvent.human_attribute_name(:language)}: #{projekt_event.language}"])
      end
      list
    end
end

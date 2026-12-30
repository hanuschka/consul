# frozen_string_literal: true

# The notifications of a phase in the new design (Tobias, 09.12.2026,
# galerie/benachrichtigungen): all of them as rows of one card, the date in a column of its
# own, the newest first. The newest stands in full, older ones are cut after three lines
# (MessageComponent). The five newest show; the rest opens with "Ältere Benachrichtigungen
# zeigen", without loading anything. Without a notification the card of an empty list says so.
#
#   render Projekts::ProjektNotifications::LogComponent.new(projekt_phase: @projekt_phase)
class Projekts::ProjektNotifications::LogComponent < ApplicationComponent
  SHOWN = 5

  def initialize(projekt_phase:)
    @projekt_phase = projekt_phase
  end

  private

    def notifications
      @notifications ||= @projekt_phase.projekt_notifications.order(created_at: :desc, id: :desc).to_a
    end

    def shown
      notifications.first(SHOWN)
    end

    def older
      notifications.drop(SHOWN)
    end

    def newest?(notification)
      notification == notifications.first
    end

    def rows(list)
      safe_join(list.map do |notification|
        render Projekts::ProjektNotifications::MessageComponent.new(notification: notification,
                                                                    full: newest?(notification))
      end)
    end
end

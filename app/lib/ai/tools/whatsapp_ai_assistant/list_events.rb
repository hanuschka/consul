class Ai::Tools::WhatsappAiAssistant::ListEvents < Ai::Tools::WhatsappAiAssistant::BaseTool
  description "Lists the participation events still to come — date, place and the link to each. " \
              "Name a project for its own dates, or pass null for the whole portal. Past events " \
              "are never returned, so nothing here has happened yet. Returns facts for you to " \
              "answer in your own words — it sends nothing to the citizen itself."

  parameters do
    optional :projekt_name,
      description: "The project name as the citizen wrote it, or null for the whole portal" do
      string
    end
  end

  def execute(projekt_name: nil)
    for_named_projekt(projekt_name) do |projekt|
      { events: ::Whatsapp::UpcomingEventsQuery.call(projekt: projekt).map { |event| row_for(event) }}
    end
  end

  private

    # Every event links to its own page, which also carries the organiser's
    # weblink where there is one, so registration is never skipped.
    def row_for(event)
      {
        title: event.title,
        starts_at: ::Whatsapp::DatePhrase.absolute_with_time(event.datetime),
        starts_in: ::Whatsapp::DatePhrase.relative(event.datetime),
        location: event.location.presence,
        projekt: projekt_title(event.projekt_phase.projekt),
        url: ::Whatsapp::ProjektLink.event_url(event)
      }.compact
    end
end

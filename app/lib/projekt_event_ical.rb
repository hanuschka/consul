# An event as a calendar file (RFC 5545), so that a visitor takes it into Outlook, Google,
# Apple or the calendar of a phone. Times go out in UTC; every calendar shows them in its
# own zone. Without an end the event is a moment, as on its page.
class ProjektEventIcal
  LINE_LENGTH = 75

  def initialize(projekt_event, url:, host:)
    @projekt_event = projekt_event
    @url = url
    @host = host
  end

  def to_s
    lines = [
      "BEGIN:VCALENDAR",
      "VERSION:2.0",
      "PRODID:-//demokratie.today//Consul//DE",
      "CALSCALE:GREGORIAN",
      "METHOD:PUBLISH",
      "BEGIN:VEVENT",
      "UID:projekt-event-#{@projekt_event.id}@#{@host}",
      "DTSTAMP:#{utc(Time.current)}",
      "DTSTART:#{utc(@projekt_event.datetime)}",
      ("DTEND:#{utc(@projekt_event.end_datetime)}" if @projekt_event.end_datetime.present?),
      "SUMMARY:#{escape(@projekt_event.title)}",
      ("LOCATION:#{escape(@projekt_event.location)}" if @projekt_event.location.present?),
      "DESCRIPTION:#{escape(description)}",
      "URL:#{@url}",
      "END:VEVENT",
      "END:VCALENDAR"
    ].compact

    lines.map { |line| fold(line) }.join("\r\n") + "\r\n"
  end

  def filename
    "#{@projekt_event.title.to_s.parameterize.presence || "veranstaltung"}.ics"
  end

  private

    # The description as plain text, followed by the address of the page.
    def description
      text = Nokogiri::HTML5.fragment(@projekt_event.description.to_s.gsub(%r{<br\s*/?>|</p>}i, "\n")).text
      [text.strip.presence, @url].compact.join("\n\n")
    end

    def utc(time)
      time.utc.strftime("%Y%m%dT%H%M%SZ")
    end

    def escape(text)
      text.to_s.gsub(/[\\;,]/) { |char| "\\#{char}" }.gsub(/\r?\n/) { "\\n" }
    end

    # Lines longer than 75 octets go on in the next line after a space, without splitting
    # a character.
    def fold(line)
      parts = []
      current = +""
      line.each_char do |char|
        limit = parts.empty? ? LINE_LENGTH : LINE_LENGTH - 1
        if current.bytesize + char.bytesize > limit
          parts << current
          current = +""
        end
        current << char
      end
      parts << current
      parts.join("\r\n ")
    end
end

# frozen_string_literal: true

# One notification as a row of the log (LogComponent): the date written out, the subject and
# the text. The backend takes the text as plain lines; paragraphs and line breaks stay, links
# and mail addresses become links. full: false cuts the text after three lines where it is
# longer and offers "Weiterlesen" (custom/dt_voices.js); the whole text stays in the page.
class Projekts::ProjektNotifications::MessageComponent < ApplicationComponent
  attr_reader :notification
  delegate :wysiwyg, :auto_link_already_sanitized_html, to: :helpers

  def initialize(notification:, full: false)
    @notification = notification
    @full = full
  end

  private

    def full?
      @full
    end

    def date
      notification.created_at.to_date
    end

    # "7. Dezember 2026"
    def date_text
      l(date, format: t("custom.projekts.projekt_notifications.date_format"))
    end

    def body
      notification.body.to_s.strip
    end

    # An empty line starts a new paragraph, a single break stays a break (the stylesheet keeps
    # it). So a cut text can show three lines of text and not an empty one among them.
    def text
      return linked(body) unless lines?

      safe_join(body.split(/(?:\r?\n[ \t]*){2,}/).map { |part| tag.p(linked(part)) })
    end

    def linked(html)
      auto_link_already_sanitized_html(wysiwyg(html))
    end

    # A text that brings its own paragraphs (an import) is taken as it is.
    def lines?
      !body.match?(/<(p|br|ul|ol|div)\b/i)
    end

    def text_id
      "dt-message-text-#{notification.id}"
    end
end

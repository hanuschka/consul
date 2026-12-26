# What the chat opens with: the filled-in projekt in a few lines, what is still
# open, and what the admin can ask for.
class ProjektTemplates::BuildStartMessage < ApplicationService
  def initialize(draft:)
    @draft = draft
  end

  def call
    [
      "## #{t(:title, template: escape(draft.template.title))}",
      t(:intro),
      projekt_lines,
      "### #{I18n.t("adm.projekts.imports.initial_message.phases")}",
      phase_lines,
      warning,
      open_places,
      t(:outro)
    ].compact.join("\n\n")
  end

  private

    attr_reader :draft

    def projekt_lines
      lines = { title: escape(draft.name), period: period(draft.starts_on..draft.ends_on) }

      lines.map do |key, value|
        "**#{I18n.t("adm.projekts.imports.initial_message.#{key}")}:** #{value}"
      end.join("\n\n")
    end

    def phase_lines
      draft.phase_summaries.map do |phase|
        "- **#{escape(phase.name)}**#{" (#{period(phase.period)})" if phase.period}#{stages(phase)}"
      end.join("\n")
    end

    def stages(phase)
      return if phase.stages.empty?

      ": #{phase.stages.map { |stage| "#{escape(stage.name)} (#{period(stage.period)})" }.join(", ")}"
    end

    def warning
      return if draft.schedule.too_short_phases.empty?

      "**#{draft.too_short_notice}**"
    end

    def open_places
      return if draft.open_placeholders.empty?

      "#{t(:open_places, count: draft.open_placeholders.size)} " \
        "#{draft.open_placeholders.map { |name| escape(name) }.join("; ")}"
    end

    def period(dates)
      [dates.begin, dates.end].uniq.map { |date| date.strftime("%d.%m.%Y") }.join(" – ")
    end

    # The message is rendered as Markdown.
    def escape(text)
      text.gsub(/[\\`*_\[\]<>#]/) { |character| "\\#{character}" }
    end

    def t(key, **options)
      I18n.t("adm.projekts.templates.start_message.#{key}", **options)
    end
end

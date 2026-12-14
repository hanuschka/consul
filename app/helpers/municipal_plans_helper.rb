module MunicipalPlansHelper
  LIST_ITEM = /\A\s*[-–•*]\s+(?=\S)/

  def municipal_plan_text(text)
    paragraphs = text.to_s.gsub(/\r\n?/, "\n").split(/\n\n+/).map { |paragraph| paragraph.split("\n") }
    return simple_format(text) if paragraphs.flatten.none? { |line| line.match?(LIST_ITEM) }

    safe_join(paragraphs.flat_map { |lines| municipal_plan_text_blocks(lines) }, "\n\n")
  end

  # Where a Vorhaben stands, as the first chip of its page: archived, new or recently updated.
  def municipal_plan_status_label(municipal_plan)
    if municipal_plan.archived?
      t("custom.municipal_plans.show.hero.status_archived_chip")
    elsif municipal_plan.newly_added?
      t("custom.municipal_plans.show.hero.status_new")
    elsif municipal_plan.recently_updated?
      t("custom.municipal_plans.show.hero.status_updated")
    end
  end

  def municipal_plan_sorted_topics(municipal_plan)
    municipal_plan.topics.select { |topic| topic.name.present? }
                  .sort_by { |topic| MunicipalPlan.name_sort_key(topic.name) }
  end

  def municipal_plan_updated_on(municipal_plan)
    t("custom.municipal_plans.show.updated_on",
      date: l(municipal_plan.display_updated_on, format: "%d.%m.%Y"))
  end

  private

    def municipal_plan_text_blocks(lines)
      lines.chunk_while { |line, next_line| line.match?(LIST_ITEM) == next_line.match?(LIST_ITEM) }
           .filter_map do |run|
        if run.first.match?(LIST_ITEM)
          tag.ul(safe_join(run.map { |line| tag.li(sanitize(line.sub(LIST_ITEM, "").strip)) }))
        elsif run.join.present?
          simple_format(run.join("\n"))
        end
      end
    end
end

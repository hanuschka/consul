# Turns a draft into the bundle a projekt copy is built from, so a projekt from
# a template runs through the same import as one from another instance. The ids
# in it only connect the records of this one bundle.
class ProjektTemplates::BuildBundle < ApplicationService
  SECTION_BOX_STYLE = "background: #f1f5f9; " \
                      "background: color-mix(in srgb, var(--brand-color, #1779ba) 10%, #ffffff); " \
                      "border: 1px solid #dde1e6; border-radius: 12px; " \
                      "padding: 16px 20px; margin: 0 0 20px;".freeze
  SECTION_TEXT_STYLE = "font-size: 1rem; line-height: 1.6; color: #1b1f24;".freeze

  def initialize(draft:)
    @draft = draft
    @template = draft.template
    @last_ids = Hash.new(0)
  end

  def call
    {
      "format_version" => Projekts::SerializeForCopy::FORMAT_VERSION,
      "projekt" => projekt_node,
      "page" => page_node,
      "projekt_settings" => settings,
      "phases" => draft.phases.map.with_index(1) { |phase, position| phase_node(phase, position) },
      "content_blocks" => content_block_nodes
    }
  end

  private

    attr_reader :draft, :template, :last_ids

    delegate :schedule, to: :draft

    def projekt_node
      node(
        Projekt,
        "name" => draft.name,
        "total_duration_start" => schedule.starts_on.iso8601,
        "total_duration_end" => schedule.ends_on.iso8601
      )
    end

    def page_node
      node(
        SiteCustomization::Page, {},
        "title" => draft.name, "subtitle" => draft.text("projekt.subtitle")
      )
    end

    def settings
      template.projekt["settings"].map { |key, value| { "key" => key, "value" => value } }
    end

    def phase_node(phase, position)
      key = phase["key"]
      period = schedule.phase_period(key)

      {
        "model" => phase["type"],
        "source_id" => template.phase_id(key),
        "attributes" => {
          "active" => true,
          "given_order" => position,
          "user_status" => phase["user_status"],
          "start_date" => period&.begin&.iso8601,
          "end_date" => period&.end&.iso8601
        },
        "translations" => { template.locale => { "phase_tab_name" => draft.text("#{key}.name") }},
        "resources" => resources(phase)
      }
    end

    def resources(phase)
      key = phase["key"]

      {
        "milestones" => milestone_nodes(key, phase["milestones"].to_a),
        "plain" => { "ProjektEvent" => event_nodes(key, phase["events"].to_a) },
        "polls" => phase["survey"].present? ? [poll_node(key, phase["survey"])] : [],
        "budgets" => phase["budget"].present? ? [budget_node(key, phase["budget"])] : [],
        "formular" => phase["fields"].present? ? { "fields" => field_nodes(key, phase["fields"]) } : nil
      }
    end

    # The projekt page shows the description of a milestone, not its title.
    def milestone_nodes(key, milestones)
      milestones.each_index.map do |index|
        id = "#{key}.#{index + 1}"
        title = draft.text("#{id}.title")

        node(
          Milestone,
          { "publication_date" => schedule.milestone_date(key, index + 1).iso8601 },
          "title" => title,
          "description" => "<p><strong>#{escape(title)}</strong></p>#{paragraph(draft.text("#{id}.text"))}"
        )
      end
    end

    def event_nodes(key, events)
      events.each_index.map do |index|
        id = "#{key}.#{index + 1}"
        starts_at, ends_at = schedule.event_period(key, index + 1)

        node(
          ProjektEvent,
          { "datetime" => starts_at.iso8601, "end_datetime" => ends_at.iso8601 },
          "title" => draft.text("#{id}.title"),
          "location" => draft.text("#{id}.location"),
          "description" => paragraph(draft.text("#{id}.text"))
        )
      end
    end

    def budget_node(key, budget)
      price = ProjektTemplate::Amount.parse(draft.placeholders[budget["amount"]])

      node(
        Budget,
        { "currency_symbol" => "€", "voting_style" => "knapsack", "published" => true },
        "name" => draft.name
      ).merge(
        "group" => node(Budget::Group, {}, "name" => "default_group"),
        "heading" => node(Budget::Heading, { "price" => price.to_i }, "name" => "default_heading"),
        "phases" => stage_nodes(key, budget["stages"])
      )
    end

    # A budget always has a stage of every kind; the ones the template does not
    # use are switched off and wait behind the last stage before them.
    def stage_nodes(key, stages)
      last_day = schedule.phase_period(key).begin

      Budget::Phase::PHASE_KINDS.map do |kind|
        index = stages.index { |stage| stage["kind"] == kind }
        next unused_stage_node(kind, last_day) if index.nil?

        period = schedule.stage_period(key, index + 1)
        last_day = period.end + 1
        id = "#{key}.#{index + 1}"

        stage_node(
          kind, period.begin, last_day,
          enabled: true,
          translations: {
            "name" => draft.text("#{id}.name"), "summary" => paragraph(draft.text("#{id}.summary"))
          }
        )
      end
    end

    def unused_stage_node(kind, starts_on)
      stage_node(kind, starts_on, starts_on + 1.month, enabled: false)
    end

    # The end is the moment the next stage begins.
    def stage_node(kind, starts_on, ends_before, enabled:, translations: nil)
      node(
        Budget::Phase,
        {
          "kind" => kind,
          "starts_at" => starts_on.in_time_zone.iso8601,
          "ends_at" => ends_before.in_time_zone.iso8601,
          "enabled" => enabled
        },
        translations
      )
    end

    def poll_node(key, survey)
      node(
        Poll, { "live" => false },
        "name" => draft.text("#{key}.title"),
        "summary" => paragraph(draft.text("#{key}.summary"))
      ).merge("questions" => question_nodes(key, survey))
    end

    def question_nodes(key, survey)
      sections = sections_with_questions(key, survey)
      position = 0

      sections.each.with_index(1).flat_map do |(section_number, questions), section_position|
        intro = section_intro("#{key}.s#{section_number}", section_position, sections.size)

        questions.each_with_index.flat_map do |(id, question), index|
          position += 1
          question_with_items(id, question, position, index.zero? ? intro : nil)
        end
      end
    end

    # The remaining questions by the number of their section. Questions are
    # numbered through all sections; a section without any is left out.
    def sections_with_questions(key, survey)
      number = 0

      survey["sections"].each.with_index(1).to_h do |section, section_number|
        questions = section["questions"].map { |question| ["#{key}.q#{number += 1}", question] }

        [section_number, questions.reject { |id, _question| draft.removed?(id) }]
      end.compact_blank
    end

    def section_intro(id, position, total)
      heading = I18n.t(
        "adm.projekts.templates.survey_section",
        position: position, total: total, title: draft.text("#{id}.title"), locale: template.locale
      )
      duration = I18n.t(
        "adm.projekts.templates.survey_duration",
        duration: draft.text("#{id}.duration"), locale: template.locale
      )

      %(<div style="#{SECTION_BOX_STYLE}">) +
        %(<p style="margin: 0 0 4px; font-weight: 700; #{SECTION_TEXT_STYLE}">#{escape(heading)}</p>) +
        %(<p style="margin: 0; #{SECTION_TEXT_STYLE}">#{escape(draft.text("#{id}.text"))}</p>) +
        %(<p style="margin: 8px 0 0; #{SECTION_TEXT_STYLE}">#{escape(duration)}</p></div>)
    end

    # A question with statements to rate is a parent whose statements are
    # questions of their own.
    def question_with_items(id, question, position, intro)
      parent = question_node(id, position, intro: intro, bundle: question["items"].present?)
      return [parent.merge("answers" => answer_nodes(id, question),
"votation_type" => votation_type(question))] if
        question["items"].blank?

      [parent.merge("answers" => [], "votation_type" => votation_type(question))] +
        item_nodes(id, question, parent["source_id"])
    end

    def item_nodes(id, question, parent_id)
      remaining = question["items"].each_index.map { |index| "#{id}.i#{index + 1}" }
        .reject { |item_id| draft.removed?(item_id) }

      remaining.map.with_index(1) do |item_id, position|
        question_node(item_id, position).merge(
          "references" => { "parent_question_id" => parent_id },
          "votation_type" => votation_type({}),
          "answers" => (1..question["scale"]).map { |step| answer_node(step.to_s, step) }
        )
      end
    end

    def question_node(id, position, intro: nil, bundle: false)
      hint = draft.text("#{id}.hint")

      node(
        Poll::Question,
        { "given_order" => position, "show_images" => false, "bundle_question" => bundle },
        {
          "title" => draft.text("#{id}.title"),
          "description" => hint.present? ? paragraph(hint) : nil,
          "intro" => intro
        }.compact
      )
    end

    def answer_nodes(id, question)
      return [answer_node(question["free_text"], 1, open: true)] if question["free_text"].present?

      remaining = question["answers"].each.with_index(1)
        .map { |answer, number| ["#{id}.a#{number}", answer] }
        .reject { |answer_id, _answer| draft.removed?(answer_id) }

      remaining.map.with_index(1) do |(answer_id, answer), position|
        answer_node(draft.text(answer_id), position, open: answer["free_text"].present?)
      end
    end

    def answer_node(title, position, open: false)
      node(Poll::Question::Answer, { "given_order" => position, "open_answer" => open }, "title" => title)
    end

    def votation_type(question)
      multiple = question["multiple"].present?
      max_votes = question["max_votes"] || question["answers"].to_a.size

      node(
        VotationType,
        "vote_type" => multiple ? "multiple" : "unique", "max_votes" => multiple ? max_votes : nil
      )
    end

    def field_nodes(key, fields)
      fields.map.with_index(1) do |field, position|
        id = "#{key}.f#{position}"
        hint = draft.text("#{id}.hint")

        node(
          FormularField,
          {
            "given_order" => position,
            "kind" => field["kind"],
            "required" => field["required"].present?,
            "options" => field_options(id, field)
          },
          "name" => draft.text("#{id}.name"), "description" => hint.present? ? paragraph(hint) : nil
        )
      end
    end

    def field_options(id, field)
      choices = field["choices"].to_a.each_index.map { |index| draft.text("#{id}.c#{index + 1}") }
      return { "choices" => choices, "drop_down_options" => choices.join(", ") } if choices.any?
      return {} if field["confirmation"].blank?

      {
        "email_for_confirmation" => "1",
        "email_for_confirmation_subject" => draft.text("#{id}.confirmation_subject"),
        "email_for_confirmation_text" => draft.text("#{id}.confirmation_text")
      }
    end

    def content_block_nodes
      bodies = template.numbered_content_blocks.filter_map do |block|
        html = block.render(removed_phases: draft.removed_phases) do |id, text|
          id.present? ? draft.text(id) || text : address(text)
        end
        [block, html] if html.present?
      end

      bodies.map.with_index(1) do |(block, html), position|
        node(
          SiteCustomization::ContentBlock,
          { "name" => "custom", "locale" => template.locale, "position" => position },
          "body" => html
        ).merge("source_key" => "block_#{block.number}")
      end
    end

    # A phone number is written for reading and dialled without the spaces.
    def address(href)
      filled = draft.marks.fill(href)
      return filled if !filled.start_with?("tel:") || filled.include?("[")

      "tel:#{filled.delete("^+0-9")}"
    end

    def node(model, attributes, translations = nil)
      {
        "model" => model.name,
        "source_id" => last_ids[model.name] += 1,
        "attributes" => attributes,
        "translations" => translations.present? ? { template.locale => translations } : {}
      }
    end

    def paragraph(text)
      "<p>#{escape(text)}</p>"
    end

    def escape(text)
      ERB::Util.html_escape(text).to_str
    end
end

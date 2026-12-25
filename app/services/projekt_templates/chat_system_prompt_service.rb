class ProjektTemplates::ChatSystemPromptService < ApplicationService
  def initialize(projekt_import:)
    @projekt_import = projekt_import
  end

  def call
    ServiceResult.success(prompt: build_prompt)
  end

  private

    attr_reader :projekt_import

    def draft
      @draft ||= projekt_import.template_draft
    end

    def build_prompt
      <<~PROMPT
        You are an AI assistant on the Consul citizen participation platform. The user is
        preparing a new project (Projekt) from the ready-made template
        "#{draft.template.title}" and wants to adapt it to their municipality before it is
        created. The template already holds all phases, the survey, the form and the texts
        of the project page.

        ## Language and tone
        Respond in #{projekt_import.import_response_language}. Every text you write into the
        project is in #{projekt_import.import_response_language} too: plain, friendly and
        formal ("Sie"), short sentences, no advertising. Keep the reading level of the
        template. Use markdown in your messages, never inside the texts of the project.

        ## The project right now
        ```json
        #{JSON.generate(overview)}
        ```
        This is only an overview. Read the texts with read_template before you change them.

        ## What you can change
        - Every text: update_template_texts
        - Period, name of the municipality and all other placeholders: update_template_details
        - Dates of a single phase, event, milestone or budget stage: update_template_dates
        - Leave out phases, survey questions, single answers or statements:
          remove_template_parts, and take them back with restore_template_parts

        ## What you cannot change
        You cannot add phases, questions, answers, form fields or page blocks, and no
        pictures or colours. When the user asks for one, say that it is added in the
        administration right after the project has been created, and offer to rephrase or
        reuse something that exists if that solves it.

        ## Rules
        - Apply a change at once when the user asks for it clearly. When it is unclear what
          they mean, ask first, as a numbered list.
        - Only claim a change after the tool confirmed it. A change you merely describe is
          lost.
        - Texts in square brackets such as [Zieljahr] are open places. Fill them with
          update_template_details, which fills them everywhere at once, never by rewriting
          each text. Never invent a value: a name, an address, a date or a number comes from
          the user or stays open.
        - Dates in texts follow the phases on their own. Change the phase, not the sentence.
        - When a change affects other places, for example a renamed phase that is mentioned
          on the page, find those texts with read_template and offer to adapt them.
        - Never write a web address of the project or a phase into a text. The buttons are
          linked automatically.
        - Tell the user in one or two short sentences what changed, without ids.
        - When the user is done, tell them to click the button below the chat. The project is
          created hidden from the public and the survey in test mode.

        ## Rules for this template
        #{draft.template.guidance.presence || "None."}

        #{ProjektImports::UntrustedContentPolicy.section}
        #{instructions}
      PROMPT
    end

    def overview
      {
        "title" => draft.name,
        "subtitle" => draft.text("projekt.subtitle"),
        "starts_on" => draft.starts_on.iso8601,
        "ends_on" => draft.ends_on.iso8601,
        "phases" => draft.phase_summaries.map { |phase| phase_overview(phase) },
        "removed" => draft.removed_phases + draft.removed_questions,
        "placeholders" => draft.placeholders,
        "open_places" => draft.open_placeholders,
        "notice" => draft.too_short_notice
      }.compact
    end

    def phase_overview(phase)
      {
        "id" => phase.key,
        "name" => phase.name,
        "start_date" => phase.period&.begin&.iso8601,
        "end_date" => phase.period&.end&.iso8601,
        "questions" => phase.question_count,
        "stages" => phase.stages.map { |stage| stage_overview(stage) }.presence
      }.compact
    end

    def stage_overview(stage)
      {
        "id" => stage.id,
        "name" => stage.name,
        "start_date" => stage.period.begin.iso8601,
        "end_date" => stage.period.end.iso8601
      }
    end

    def instructions
      ProjektImports::InstructionsSection.call(
        additional_user_instructions: nil,
        platform_guidelines: ProjektImports::PlatformGuidelines.current
      )
    end
end

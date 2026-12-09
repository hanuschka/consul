# The admin-written part of an import's system prompt, shared by the first
# analysis and the chat so both read the same rules in the same order. With no
# platform guidelines it is exactly the section imports carried before them.
class ProjektImports::InstructionsSection < ApplicationService
  def initialize(additional_user_instructions:, platform_guidelines: nil)
    @additional_user_instructions = additional_user_instructions.to_s
    @platform_guidelines = platform_guidelines || ProjektImports::PlatformGuidelines.new
  end

  def call
    [
      municipality_context_section,
      platform_guidelines_section,
      admin_instructions_section
    ].compact.join("\n\n")
  end

  private

    def municipality_context_section
      context = @platform_guidelines.municipality_context
      return if context.blank?

      <<~SECTION.strip
        ## Background about the municipality

        #{::Ai::EvaluationContext::LABEL}
        #{context}
      SECTION
    end

    def platform_guidelines_section
      guidelines = @platform_guidelines.guidelines
      return if guidelines.blank?

      <<~SECTION.strip
        ## Platform guidelines for imported projects

        The platform's staff set these guidelines for every project imported on
        this platform. Follow them when you structure and word the project.

        #{guidelines}
      SECTION
    end

    # The admin's notes are the one piece of free text that IS an instruction,
    # so they live here rather than next to the document, where the document
    # could forge a section that looks just like them.
    def admin_instructions_section
      instructions = @additional_user_instructions
      return if instructions.blank?

      [
        "## Instructions from the administrator",
        instructions.rstrip,
        precedence_note
      ].compact.join("\n\n")
    end

    def precedence_note
      guidelines = @platform_guidelines.guidelines
      return if guidelines.blank?

      "These instructions were written for this import and take precedence " \
        "over the platform guidelines wherever the two conflict."
    end
end

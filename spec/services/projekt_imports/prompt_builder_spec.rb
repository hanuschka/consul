require "rails_helper"

describe ProjektImports::PromptBuilder do
  let(:templates) do
    (1..12).map do |id|
      { "id" => id, "name" => "template-#{id}", "description" => "Description #{id}", "content" => "<p>#{id}</p>" }
    end
  end

  let(:refs) { { "content_block_templates" => templates } }

  def build_prompt(random: Random.new(1))
    ProjektImports::PromptBuilder.new(
      base_prompt: "Base prompt",
      refs: refs,
      response_language: "English",
      random: random
    ).call
  end

  def offered_template_ids(prompt)
    prompt.scan(/^  (\d+) — template-/).flatten.map(&:to_i)
  end

  describe "template list" do
    it "offers every template, in a different order for two imports" do
      first_order = offered_template_ids(build_prompt(random: Random.new(1)))
      second_order = offered_template_ids(build_prompt(random: Random.new(2)))

      expect(first_order).to match_array(templates.map { |template| template["id"] })
      expect(second_order).to match_array(first_order)
      expect(second_order).not_to eq first_order
    end
  end

  describe "admin instructions" do
    let(:guidelines_text) { "Sprich die Bürgerinnen und Bürger mit „Sie“ an." }
    let(:instructions_text) { "Sprich Jugendliche mit „du“ an." }

    def prompt_with(additional_user_instructions: nil, guidelines: nil, municipality_context: nil)
      ProjektImports::PromptBuilder.new(
        base_prompt: "Base prompt",
        refs: refs,
        response_language: "English",
        additional_user_instructions: additional_user_instructions,
        platform_guidelines: ProjektImports::PlatformGuidelines.new(
          guidelines: guidelines,
          municipality_context: municipality_context
        ),
        random: Random.new(1)
      ).call
    end

    def prompt_without_guidelines(additional_user_instructions: nil)
      ProjektImports::PromptBuilder.new(
        base_prompt: "Base prompt",
        refs: refs,
        response_language: "English",
        additional_user_instructions: additional_user_instructions,
        random: Random.new(1)
      ).call
    end

    it "leaves the prompt as it was when the guidelines field is empty" do
      expect(prompt_with(additional_user_instructions: instructions_text))
        .to eq prompt_without_guidelines(additional_user_instructions: instructions_text)
      expect(prompt_with).to eq prompt_without_guidelines
    end

    it "keeps the per-import section imports carried before platform guidelines" do
      expect(prompt_without_guidelines(additional_user_instructions: "Zielgruppe: Familien\n"))
        .to include "## Instructions from the administrator\n\nZielgruppe: Familien\n\n"
    end

    it "carries the guidelines alone when no per-import instructions were given" do
      prompt = prompt_with(guidelines: guidelines_text)

      expect(prompt).to include "## Platform guidelines for imported projects"
      expect(prompt).to include guidelines_text
      expect(prompt).not_to include "## Instructions from the administrator"
      expect(prompt).not_to include "take precedence"
    end

    it "gives both texts and marks the per-import instructions as taking precedence" do
      prompt = prompt_with(additional_user_instructions: instructions_text, guidelines: guidelines_text)

      expect(prompt.index(guidelines_text)).to be < prompt.index(instructions_text)
      expect(prompt).to include(
        "These instructions were written for this import and take precedence " \
        "over the platform guidelines wherever the two conflict."
      )
    end

    it "adds the municipality background when it was handed over" do
      prompt = prompt_with(municipality_context: "Musterstadt, 48.000 Einwohner")

      expect(prompt).to include "## Background about the municipality"
      expect(prompt).to include "#{Ai::EvaluationContext::LABEL}\nMusterstadt, 48.000 Einwohner"
    end
  end
end

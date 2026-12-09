# Wraps an import's instructions field with the platform's saved prompts: one
# can be picked to fill the field, and what was typed can be saved as a new one
# without leaving the half-filled import form.
class Adm::Projekts::Imports::SavedPromptFieldComponent < ApplicationComponent
  def initialize(prompts:)
    @prompts = prompts
  end

  private

    attr_reader :prompts
end

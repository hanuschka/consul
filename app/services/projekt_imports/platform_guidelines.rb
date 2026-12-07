# What the platform's staff want every AI-built projekt to follow, kept apart
# from the notes typed for a single import. Read when the prompt is built, so an
# edit reaches the next import and the next chat message of a running one.
class ProjektImports::PlatformGuidelines
  GUIDELINES_SETTING_KEY = "projekt_imports.guidelines".freeze
  INCLUDE_EVALUATION_CONTEXT_SETTING_KEY = "projekt_imports.include_evaluation_context".freeze
  MAX_LENGTH = 10_000

  attr_reader :guidelines, :municipality_context

  def self.current
    new(
      guidelines: Setting[GUIDELINES_SETTING_KEY],
      municipality_context: current_municipality_context
    )
  end

  def self.evaluation_context_included?
    Setting.enabled?(INCLUDE_EVALUATION_CONTEXT_SETTING_KEY)
  end

  def self.current_municipality_context
    return if !evaluation_context_included?

    Setting[::Ai::EvaluationContext::SETTING_KEY]
  end

  def self.save(guidelines:, include_evaluation_context:)
    Setting[GUIDELINES_SETTING_KEY] = normalize(guidelines)
    Setting[INCLUDE_EVALUATION_CONTEXT_SETTING_KEY] = include_evaluation_context ? "active" : nil
  end

  # Browsers submit line breaks as CRLF but count them as one character
  # against maxlength; stored as LF, the limit means the same on both ends.
  def self.normalize(guidelines)
    guidelines.to_s.gsub("\r\n", "\n").strip
  end

  def initialize(guidelines: nil, municipality_context: nil)
    @guidelines = guidelines.to_s.strip.presence
    @municipality_context = municipality_context.to_s.strip.presence
  end
end

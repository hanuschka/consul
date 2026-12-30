# One call to the model with a fixed answer format. Nil when it failed, whatever
# the reason; logged with the error class alone, because a provider error can
# echo the prompt, which holds what citizens wrote.
module EvaluationStatements::ModelCall
  REQUEST_TIMEOUT = 120

  class Unusable < StandardError; end

  private

    # Yields the answer. The block raises Unusable when it makes no sense.
    def ask_model(prompt, profile: ::Ai::ModelProfile.light, instructions: self.class::INSTRUCTIONS)
      chat = ::Ai::RubyLlmFactory
             .chat_for(profile, feature: self.class::FEATURE, request_timeout: REQUEST_TIMEOUT)
             .with_schema(self.class::SCHEMA)
             .with_instructions(::Ai::EvaluationContext.prepend_to(instructions, projekt_phase))
      answer = ::Ai::StructuredOutput.content_of(chat.ask(prompt))
      raise Unusable unless answer.is_a?(Hash)

      yield answer
    rescue StandardError => e
      Rails.logger.warn("[EvaluationStatements] #{self.class::FEATURE} failed: #{e.class.name}")
      nil
    end
end

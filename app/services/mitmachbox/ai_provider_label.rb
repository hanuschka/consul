# Who receives the free texts when the phase switch is on (CON-3434): the name of
# the instance's AI provider for the provider line of the phase overview. An
# instance with its own endpoint sends to that service, whatever the provider
# setting says, so it gets a neutral label and never the endpoint's address
# (Ollama runs on the instance's own server and keeps its name).
module Mitmachbox::AiProviderLabel
  KEY = "adm.projekts.phases.mitmachbox_overview.ai_providers".freeze

  def self.call
    provider = ::Ai::Settings.current_llm_provider.to_s

    return I18n.t("#{KEY}.custom_endpoint") if custom_endpoint?(provider)

    I18n.t("#{KEY}.#{provider}", default: provider)
  end

  def self.custom_endpoint?(provider)
    provider != "ollama" && ::Ai::RubyLlmFactory.api_base.present?
  end
end

# Which engine translates a language of a Mitmachbox survey in Consul, or nil
# when none can and the admin translates by hand. Leichte Sprache is always the
# AI (DeepL cannot rewrite into easy German); any other language goes to DeepL
# where the instance has it and DeepL supports the language, else to the AI.
module Mitmachbox::TranslationEngine
  EASY_LANGUAGE = "ls".freeze

  def self.for(lang)
    lang = lang.to_s

    if lang != EASY_LANGUAGE && Deepl.configured? && Deepl::Languages.mitmachbox_supported?(lang)
      :deepl
    elsif Ai::Settings.ai_available?
      :ai
    end
  end
end

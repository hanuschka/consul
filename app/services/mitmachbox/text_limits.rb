# The platform's text caps (TranslationText::MAX_LENGTH, BOX_LENGTH), kept here
# so Consul can tell what a machine translation may have before it is sent.
module Mitmachbox::TextLimits
  MAX = { "question" => 200, "option" => 40 }.freeze
  BOX = { "question" => 110, "option" => 20 }.freeze
  SOFT_HYPHEN = "\u00AD".freeze

  module_function

  # The German text as the platform counts it: soft hyphens out, runs of
  # whitespace as one space, trimmed, NFC (TranslationText.normalize).
  def normalize(text)
    text.to_s.delete(SOFT_HYPHEN).unicode_normalize(:nfc).gsub(/\s+/, " ").strip
  end

  # The most an AI text in Leichte Sprache may have for the box: the box length
  # of its kind, or the length of the normalised German where that is longer,
  # never over the cap of the kind (TranslationText.box_length).
  def box_length(kind, german)
    [[BOX.fetch(kind), normalize(german).length].max, MAX.fetch(kind)].min
  end
end

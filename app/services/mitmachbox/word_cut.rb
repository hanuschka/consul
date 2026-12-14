# Cuts a text to a character limit after a whole word, the way board texts are
# cut wherever Consul has to fit them to the platform's caps (the defaults and
# the AI draft).
module Mitmachbox::WordCut
  module_function

  # At most limit characters, cut after a whole word; a single word longer than
  # the limit is cut hard. Whitespace is squished first, no ellipsis.
  def call(text, limit)
    text = text.to_s.squish
    return text if text.length <= limit

    head = text[0, limit]
    return head.rstrip if text[limit] == " "

    head.include?(" ") ? head.sub(/\s+\S*\z/, "") : head
  end
end

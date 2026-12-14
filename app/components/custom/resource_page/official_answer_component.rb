# frozen_string_literal: true

# The answer of the administration on the sheet of an entry, the same for every module: a band
# right below the image (decided 14.12.2026, galerie/pruefung-band in the dt repository). Its
# head says that the administration has answered, for a budget investment what the review
# found and what it costs; the text and the files that belong to it open below the head.
# ResourcePage::SheetComponent places it; a page only hands in what differs from the answer.
class ResourcePage::OfficialAnswerComponent < ApplicationComponent
  TONES = %i[success error].freeze

  attr_reader :resource, :fact, :label

  # title:  what the head says instead of the default (the result of a review)
  # tone:   :success or :error, the colour and the symbol of the band
  # fact:   a short line beside the head (what the administration estimates it costs)
  # text:   the text instead of the official answer of the entry (the explanation of a review)
  # label:  a small line above the text (that it tells what the administration changed)
  # toggle: the words that open the text
  def initialize(resource:, title: nil, tone: :success, fact: nil, text: nil, label: nil, toggle: nil)
    @resource = resource
    @title = title
    @tone = TONES.include?(tone) ? tone : :success
    @fact = fact
    @text = text
    @label = label
    @toggle = toggle
  end

  # A band with a title of its own stands even without a text: it says the result.
  def render?
    @title.present? || text.present? || documents.any?
  end

  def title
    @title.presence || t("custom.shared.detail.official_answer_given")
  end

  def toggle
    @toggle.presence || t("custom.shared.detail.read_official_answer")
  end

  def text
    @text.nil? ? resource.try(:official_answer) : @text
  end

  def more?
    text.present? || documents.any?
  end

  def classes
    ["dt-detail-answer", "-#{@tone}"]
  end

  def heading_id
    dom_id(resource, :answer)
  end

  def sanitized_text
    helpers.auto_link_already_sanitized_html(AdminWYSIWYGSanitizer.new.sanitize(text))
  end

  def documents
    attachments = resource.try(:official_answer_documents)
    attachments.respond_to?(:attached?) && attachments.attached? ? attachments : []
  end
end

# frozen_string_literal: true

# The answer of the administration on the sheet of an entry, the same for every module: a band
# right below the image (decided 14.12.2026, galerie/pruefung-band in the dt repository). Its
# head says that the administration has answered, for a budget investment what the review
# found; the text and the files that belong to it open below the head. The price of a budget
# investment is not in it: the box beside the sheet names it already.
# ResourcePage::SheetComponent places it; a page only hands in what differs from the answer.
class ResourcePage::OfficialAnswerComponent < ApplicationComponent
  TONES = %i[success error neutral].freeze

  attr_reader :resource, :label

  # title:  what the head says instead of the default (the result of a review)
  # tone:   :success, :error or :neutral (says no verdict), the colour and the symbol of the band
  # text:   the text instead of the official answer of the entry (the explanation of a review)
  # label:  a small line above the text (that it tells what the administration changed)
  # toggle: the words that open the text
  # name:   tells two bands of the same entry apart (the id of the head)
  def initialize(resource:, title: nil, tone: :success, text: nil, label: nil, toggle: nil, name: :answer)
    @resource = resource
    @title = title
    @tone = TONES.include?(tone) ? tone : :success
    @text = text
    @label = label
    @toggle = toggle
    @name = name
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
    dom_id(resource, @name)
  end

  def sanitized_text
    helpers.auto_link_already_sanitized_html(AdminWYSIWYGSanitizer.new.sanitize(text))
  end

  def documents
    attachments = resource.try(:official_answer_documents)
    attachments.respond_to?(:attached?) && attachments.attached? ? attachments : []
  end
end

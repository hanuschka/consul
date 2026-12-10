# frozen_string_literal: true

# The answer of the administration above the sheet of an entry, the same for every module:
# its text and the files that belong to it.
class ResourcePage::OfficialAnswerComponent < ApplicationComponent
  attr_reader :resource

  def initialize(resource:)
    @resource = resource
  end

  def render?
    text.present? || documents.any?
  end

  def text
    resource.try(:official_answer)
  end

  def documents
    attachments = resource.try(:official_answer_documents)
    attachments.respond_to?(:attached?) && attachments.attached? ? attachments : []
  end

  def call
    tag.section(class: "dt-detail-answer", aria: { labelledby: dom_id(resource, :answer) }) do
      safe_join([
        tag.h2(t("custom.shared.detail.official_answer"), id: dom_id(resource, :answer), class: "dt-detail-answer--title"),
        (helpers.auto_link_already_sanitized_html(AdminWYSIWYGSanitizer.new.sanitize(text)) if text.present?),
        document_list
      ].compact)
    end
  end

  private

    def document_list
      return if documents.empty?

      tag.ul(class: "dt-detail-answer--documents") do
        safe_join(documents.map do |attachment|
          tag.li(link_to(attachment.filename.to_s, rails_blob_path(attachment, disposition: "attachment")))
        end)
      end
    end
end

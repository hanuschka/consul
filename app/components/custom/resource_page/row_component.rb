# frozen_string_literal: true

# One row of a card in the side column of a detail page: a sign, a short word and, where the
# row leads somewhere, an arrow at the end (an arrow out of the box where it leaves the
# platform). Without a link the row only says something (a phone number that cannot be
# dialled). What takes something away (danger) is red and has no arrow.
#
# label:  said before the word to who does not see the sign ("Telefon: 0821 …")
# suffix: said after it ("an Maria Muster", ": Ihr Vorschlag", "öffnet in neuem Tab")
# go:     :chevron or :external; false for no arrow
# count:  how many there are behind the row (the notifications an author sent)
class ResourcePage::RowComponent < ApplicationComponent
  attr_reader :text, :icon, :url, :label, :suffix, :count, :options

  def initialize(text:, icon:, url: nil, danger: false, go: :chevron, label: nil, suffix: nil, count: nil,
                 **options)
    @text = text
    @icon = icon
    @url = url
    @danger = danger
    @go = go
    @label = label
    @suffix = suffix
    @count = count
    @options = options
  end

  def call
    if url.present?
      link_to(url, class: classes, **options) { inner }
    else
      tag.div(class: classes + ["-static"], **options) { inner }
    end
  end

  private

    def classes
      ["dt-detail-row", ("-danger" if @danger)].compact
    end

    def inner
      safe_join([
        tag.i(class: icon, aria: { hidden: true }),
        tag.span(class: "dt-detail-row--text") do
          safe_join([
            (tag.span("#{label}: ", class: "dt-sr") if label.present?),
            text,
            (tag.span(suffix, class: "dt-sr") if suffix.present?)
          ].compact)
        end,
        (tag.span(count, class: "dt-detail-row--count") unless count.nil?),
        go_icon
      ].compact)
    end

    def go_icon
      return if @danger || url.blank? || !@go

      sign = @go == :external ? "fas fa-external-link-alt" : "fas fa-chevron-right"
      tag.i(class: "#{sign} dt-detail-row--go", aria: { hidden: true })
    end
end

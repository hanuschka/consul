# frozen_string_literal: true

class Resources::ListItem::AuthorComponent < ApplicationComponent
  # Everything this component reads off the author. Callers rendering a list of
  # resources should preload it to avoid a query per row.
  PRELOAD_ASSOCIATIONS = {
    author: [:organization, { image: { attachment_attachment: :blob } }]
  }.freeze

  attr_reader :resource, :author, :date, :count, :count_label

  # date:        when the entry came in; it stands below the name ("Eingereicht am ...")
  # count:       a number the card tells without an action (the supports of an investment
  #              under review); it stands at the right end of the line
  # count_label: that number in words, for screen readers and as a hint
  def initialize(resource:, date: nil, count: nil, count_label: nil)
    @resource = resource
    @author = resource.author
    @date = date
    @count = count
    @count_label = count_label
  end

  def count?
    !count.nil?
  end

  private

    def line_classes
      ["resource-item--author", ("-dated" if date.present?)]
    end

    def linkable?
      !on_behalf_of? && !author.guest?
    end

    def show_avatar?
      linkable? && author.image&.variant(:popup).present?
    end

    def on_behalf_of?
      resource.on_behalf_of.present?
    end
end

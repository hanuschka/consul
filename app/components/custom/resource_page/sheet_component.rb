# frozen_string_literal: true

# The sheet of a detail page. It continues the card a visitor came from: the image of the
# entry on top with the pills of the card over it, below it the project, the title, who
# wrote the entry and when, its topics and, as the block, its text. Where the entry has a
# place, the map closes the sheet as the image opens it.
class ResourcePage::SheetComponent < ApplicationComponent
  renders_one :pills
  renders_one :author
  renders_one :topics
  renders_one :place

  attr_reader :resource, :date

  delegate :projekt_feature?, :show_image_thumbnail?, to: :helpers

  # date:           when the entry came in; the sheet says it where no author line does
  # author_in_side: beside the text the side column names the author; the line in the head
  #                 then shows only where that column follows the text (on a phone)
  def initialize(resource:, date: nil, heading_level: 1, author_in_side: false)
    @resource = resource
    @date = date
    @heading_level = heading_level
    @author_in_side = author_in_side
  end

  def heading_tag
    "h#{@heading_level}"
  end

  def place_heading_tag
    "h#{@heading_level + 1}"
  end

  def author_classes
    ["dt-detail-author", ("-in-side" if @author_in_side)]
  end

  def image?
    resource.respond_to?(:image) && show_image_thumbnail?(resource) && image_url.present?
  end

  def image_url
    @image_url ||= variant_path([960, 700])
  end

  # For dense screens and for the full view a click on the image opens.
  def large_image_url
    @large_image_url ||= variant_path([1750, 900])
  end

  def show_projekt_link?
    resource.respond_to?(:projekt) && resource.projekt.present? &&
      projekt_feature?(resource.projekt, "general.show_related_projekt_link")
  end

  def show_date?
    date.present? && !author?
  end

  def full_view_alt
    t("custom.accessibility.banner-image.glightbox-image-alt",
      resource_type: resource.class.model_name.human, title: resource.title)
  end

  private

    def variant_path(limit)
      polymorphic_path(resource.image.attachment_variant(
        resize_to_limit: limit,
        saver: { quality: 80 },
        format: "jpeg"
      ))
    rescue ArgumentError, URI::InvalidURIError, ActiveStorage::InvariableError
      nil
    end
end

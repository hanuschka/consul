# frozen_string_literal: true

# The sheet of a detail page. It continues the card a visitor came from: the image of the
# entry on top with the pills of the card over it, below it the line above the title (the
# project, or the category where a module has no projects), the title, who wrote the entry
# and when, its topics and, as the block, its text with the video below it. Where the entry
# has a place, the map closes the sheet as the image opens it.
#
# The same sheet serves proposals, budget investments, ideas and deficiency reports: what an
# entry has (pills, topics, video, place) the sheet finds itself; a page only says what its
# module offers.
class ResourcePage::SheetComponent < ApplicationComponent
  # The line above the title, where it is not the project.
  renders_one :kicker
  # Short facts of the entry below its author: what it costs, who carries it out.
  renders_many :facts

  attr_reader :resource, :date, :map_options

  delegate :projekt_feature?, :show_image_thumbnail?, to: :helpers

  # date:           when the entry came in; the sheet says it where no author line does
  # author_in_side: beside the text the side column names the author; the line in the head
  #                 then shows only where that column follows the text (on a phone)
  # video:          false where the phase offers the video as a link in the side column
  # place:          the map closes the sheet; map_options go to the map
  # comments:       the entry has comments; on a phone a chip beside the topics leads there
  def initialize(resource:, date: nil, heading_level: 1, author_in_side: false, video: true,
                 place: false, map_options: {}, comments: false)
    @resource = resource
    @date = date
    @heading_level = heading_level
    @author_in_side = author_in_side
    @video = video
    @place = place
    @map_options = map_options
    @comments = comments
  end

  def heading_tag
    "h#{@heading_level}"
  end

  def place_heading_level
    @heading_level + 1
  end

  def author_classes
    ["dt-detail-author", ("-in-side" if @author_in_side)]
  end

  def pills
    @pills ||= Resources::PillsComponent.new(resource: resource)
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

  # An entry handed in without a name has no author line.
  def show_author?
    !resource.try(:submitted_anonymously?) && resource.try(:author).present?
  end

  def show_date?
    date.present? && !show_author?
  end

  def labels?
    resource.respond_to?(:labels_available?) && resource.labels_available? &&
      resource.projekt_labels.any?
  end

  def comments?
    @comments
  end

  def topics?
    labels? || comments?
  end

  def comments_count
    @comments_count ||= resource.comments.count
  end

  def comments_chip_text
    if comments_count.zero?
      t("custom.shared.detail.comment_first")
    else
      t("custom.shared.detail.comments_count", count: comments_count)
    end
  end

  def video?
    @video && resource.try(:video_url).present?
  end

  def text?
    content.present? || video?
  end

  def place?
    @place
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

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
  # A sign in front of the line above the title and the title (the calendar sheet of an event).
  renders_one :emblem
  # Where the entry stands, as the first chip below the title ("Neu", "Archiviert").
  renders_one :status_chip
  # Chips below the title: the topics or kinds of the entry, a link where they filter the list.
  renders_many :chips, ->(text:, url: nil, icon: nil, **options) do
    inner = safe_join([(tag.i(class: icon, aria: { hidden: true }) if icon), text].compact, " ")
    if url
      link_to(url, class: "dt-detail-chip", **options) { inner }
    else
      tag.span(class: "dt-detail-chip", **options) { inner }
    end
  end
  # One line each below the chips: where, since when, which version.
  renders_many :meta_items, ->(icon:, text:, label: nil, **options) do
    tag.li(**options) do
      safe_join([
        tag.i(class: "fas fa-#{icon}", aria: { hidden: true }),
        (tag.span("#{label}: ", class: "dt-sr") if label.present?),
        text
      ].compact)
    end
  end
  # Short facts of the entry below its author: what it costs, who carries it out.
  renders_many :facts
  # Sections of the sheet below the text (ResourcePage::SectionComponent), above the map.
  renders_one :sections
  # The band right below the image where a page hands in its own (ResourcePage::OfficialAnswerComponent
  # with the result of a review): it says where the review stands, so the pill that says the
  # same leaves the image. Without it the sheet shows the official answer of the entry there.
  renders_one :band
  # A second answer right below the band (the result of a review beside the note of its criteria
  # check). It never says the status of the entry, so the pills stay as they are.
  renders_one :second_band

  attr_reader :resource, :date, :map_options, :chips_label, :text_title

  delegate :projekt_feature?, :show_image_thumbnail?, to: :helpers

  # date:           when the entry came in; the sheet says it where no author line does
  # author_in_side: beside the text the side column names the author; the line in the head
  #                 then shows only where that column follows the text (on a phone)
  # video:          false where the phase offers the video as a link in the side column
  # place:          the map closes the sheet; map_options go to the map. A hash names the
  #                 place above the map (heading_text:, address:, see ResourcePage::PlaceComponent)
  # comments:       the entry has comments; on a phone a chip beside the topics leads there
  # author:         false where the page names nobody, although the entry has an author
  # image:          false where the module does not show images
  # chips_label:    what the chips are, for who does not see them
  # text_title:     the heading of the text, for who does not see that it is the summary
  def initialize(resource:, date: nil, heading_level: 1, author_in_side: false, video: true,
                 place: false, map_options: {}, comments: false, author: true, image: true,
                 chips_label: nil, text_title: nil)
    @resource = resource
    @date = date
    @heading_level = heading_level
    @author_in_side = author_in_side
    @video = video
    @place = place
    @map_options = map_options
    @comments = comments
    @author = author
    @image = image
    @chips_label = chips_label
    @text_title = text_title
  end

  def heading_tag
    "h#{@heading_level}"
  end

  def place_heading_level
    @heading_level + 1
  end

  def text_heading_tag
    "h#{@heading_level + 1}"
  end

  def chip_row?
    status_chip? || chips?
  end

  # What the page says about the place above the map, where it says something.
  def place_options
    @place.is_a?(Hash) ? @place : {}
  end

  def author_classes
    ["dt-detail-author", ("-in-side" if @author_in_side)]
  end

  def pills
    @pills ||= Resources::PillsComponent.new(resource: resource, status: !band?)
  end

  def image?
    @image && resource.respond_to?(:image) && show_image_thumbnail?(resource) && image_url.present?
  end

  # What opens the sheet: the video the author uploaded, once it plays, else the photo of the
  # entry, else the picture of its project, else a band with the pattern of its module.
  # Nothing where the module shows no images (image: false). The crop of the map, which the
  # card shows, has no place here: the map itself closes the sheet.
  def hero
    @hero ||= if !@image then :none
              elsif cover_video_display == :player then :video
              elsif image? then :image
              elsif projekt_image_url.present? then :projekt
              else :band
              end
  end

  def hero?
    hero != :none
  end

  # Where the uploaded video stands: :player, or a note while it is converted (:processing)
  # or, to its author, that converting failed (:failed). Nil without a video.
  def cover_video_display
    return @cover_video_display if defined?(@cover_video_display)

    @cover_video_display = helpers.cover_video_display(resource)
  end

  # While the video is not ready the head shows the photo as before, with a note below it.
  def cover_video_note?
    @image && cover_video_display.in?([:processing, :failed])
  end

  # The class of the sheet names the module: the band wears its pattern (list_item_placeholder.scss).
  def classes
    ["dt-detail-sheet", "-#{resource.class.model_name.param_key}"]
  end

  def projekt_image
    return @projekt_image if defined?(@projekt_image)

    projekt = resource.try(:projekt)
    @projekt_image = (projekt.image if projekt.present? && show_image_thumbnail?(projekt))
  end

  def projekt_image_url
    @projekt_image_url ||= projekt_image && variant_path([960, 700], projekt_image)
  end

  def projekt_image_url_2x
    @projekt_image_url_2x ||= projekt_image && variant_path([1750, 900], projekt_image)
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
    @author && !resource.try(:submitted_anonymously?) && resource.try(:author).present?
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
    @place.present?
  end

  def full_view_alt
    t("custom.accessibility.banner-image.glightbox-image-alt",
      resource_type: resource.class.model_name.human, title: resource.title)
  end

  private

    def variant_path(limit, image = resource.image)
      polymorphic_path(image.attachment_variant(
        resize_to_limit: limit,
        saver: { quality: 80 },
        format: "jpeg"
      ))
    rescue ArgumentError, URI::InvalidURIError, ActiveStorage::InvariableError
      nil
    end
end

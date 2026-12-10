# frozen_string_literal: true

class Resources::ListItemComponent < ApplicationComponent
  IMAGE_THUMB_SIZE = [300, 180].freeze
  IMAGE_THUMB_SIZE_2X = [600, 360].freeze

  renders_one :header
  renders_one :subheading
  renders_one :author, Resources::ListItem::AuthorComponent
  renders_one :image, ->(image:, resource:, image_placeholder_icon_class: "fa-file", map_image: nil,
                         map_marker: nil, cover_video: nil) do
    if cover_video.present?
      CoverVideos::StillFrameComponent.new(
        image_url: cover_video.still_frame(resize_to_fill: IMAGE_THUMB_SIZE, format: "jpeg"),
        image_url_2x: cover_video.still_frame(resize_to_fill: IMAGE_THUMB_SIZE_2X, format: "jpeg"),
        resource: resource
      )
    else
      @image_credits = image&.credits if helpers.show_image_thumbnail?(resource)

      if map_image.present?
        @map_credit = map_image.metadata["attribution"]
        @map_credit_html = map_image.metadata["attribution_html"]
      end

      fallback = projekt_image_of(resource)

      Shared::ResourceImageComponent.new(
        image_url: image_variant(image, IMAGE_THUMB_SIZE),
        image_url_2x: image_variant(image, IMAGE_THUMB_SIZE_2X),
        image_placeholder_icon_class: image_placeholder_icon_class,
        resource: resource,
        ai_generated: image&.ai_generated?,
        map_image: map_image,
        map_marker: map_marker,
        fallback_image_url: image_variant(fallback, IMAGE_THUMB_SIZE),
        fallback_image_url_2x: image_variant(fallback, IMAGE_THUMB_SIZE_2X),
        fallback_credits: fallback&.credits
      )
    end
  end
  renders_one :image_overlay_item
  # The topics of the entry, in the text below the description.
  renders_one :topics
  # The way to follow the entry: in the corner of a tile, next to the support of a row.
  renders_one :follow
  renders_many :additional_body_sections
  renders_many :footer_sections
  # Where the entry stands, for the row view only: the first line of the column on the right,
  # above the buttons (a period, a status, a count). A tile says the same in its header.
  renders_one :row_status

  # header_in_row: false where the status line of the row says what the header of the tile says
  def initialize(
    title:,
    description:,
    resource: nil,
    projekt: nil,
    url: nil,
    url_target: nil,
    header_style: nil,
    date: nil,
    title_heading_level: 3,
    header_in_row: true
  )
    @header_in_row = header_in_row
    @title = title
    @title_heading_level = title_heading_level
    @projekt = projekt
    @description = description
    @resource = resource
    @url = url
    @url_target = url_target

    @header_style = header_style
    @date = date
  end

  def component_class_name
    resource_name = @resource ? @resource.class.name.underscore : "resource"
    class_name = "#{resource_name}-list-item"

    class_name += " -no-header" if header.blank?
    class_name += " -no-image" if image.blank?
    class_name += " -no-row-header" unless @header_in_row

    class_name
  end

  def footer?
    footer_sections.any? || follow? || row_status?
  end

  # A foot that holds nothing but the status line of the row: a tile shows none.
  def footer_class_name
    "-row-only" if footer_sections.none? && !follow?
  end

  # The credit of the map crop is not printed on the card: one line below the
  # list names it once for all its cards (custom/map_credits.js), unless a map
  # on the page already shows it.
  def map_credit_data
    return {} if @map_credit.blank?

    {
      map_credit: @map_credit,
      map_credit_html: sanitize(@map_credit_html.presence || ERB::Util.html_escape(@map_credit),
                                tags: %w[a], attributes: %w[href title]),
      map_credit_label: t("components.shared.map_credits.label")
    }
  end

  def date
    return if @date.blank?

    l(@date, format: :date_only)
  end

  def show_projekt_breadcrumb?
    @projekt.present?
  end

  def show_body_heading?
    subheading? || show_projekt_breadcrumb? || date.present?
  end

  def title_text
    truncate(sanitize(@title), length: 72, escape: false)
  end

  def description_text
    formatted_description = @description&.gsub("</p><p>", "</p> <p>")

    truncate(sanitize(strip_tags(formatted_description)), length: 160, escape: false)
  end

  def title_heading_tag
    "h#{@title_heading_level}"
  end

  private

    # A card without its own photo and without a place wears the picture of its project
    # (Tobias 04.12.: "karte auch aufs projektbild"); a project card has only its own.
    def projekt_image_of(resource)
      return if resource.blank? || resource.is_a?(Projekt)

      projekt = resource.try(:projekt)
      projekt.image if projekt.present? && helpers.show_image_thumbnail?(projekt)
    end

    def image_variant(image, size)
      return if image.blank?

      image.attachment_variant(
        resize_to_fill: size,
        saver: { quality: 85 },
        format: "jpeg"
      )
    end
end

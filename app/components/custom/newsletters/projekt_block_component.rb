# The email block a newsletter gets for one projekt: image, title, short
# description, runtime and current phases, and a button to the projekt page,
# optionally led by an intro sentence.
# It is inserted as a regular content block, so its markup follows the
# email-safe conventions of the standard newsletter templates: tables and
# inline styles only, and absolute URLs on the instance's own origin.
class Newsletters::ProjektBlockComponent < ApplicationComponent
  CONTENT_WIDTH = 590
  FONT_FAMILY = "Arial, Helvetica, sans-serif".freeze
  TEXT_COLOR = "#333333".freeze

  attr_reader :projekt, :intro

  def initialize(projekt:, intro: nil)
    @projekt = projekt
    @intro = intro
  end

  private

    def title
      projekt.title
    end

    def description
      strip_tags(projekt.page&.subtitle.to_s).squish
    end

    def image?
      projekt.image.present? && projekt.image.attachment.attached?
    end

    def image_url
      blob_variant_url(
        projekt.image.attachment.blob.key,
        w: AdminImage::CONTENT_BLOCK_THUMB_WIDTH,
        h: AdminImage::CONTENT_BLOCK_THUMB_HEIGHT,
        **email_link_options
      )
    end

    def runtime
      @runtime ||= Newsletters::ProjektRuntimeTextService.call(projekt)
    end

    def current_phase_titles
      @current_phase_titles ||= projekt.projekt_phases.current.frontend_visible.sorted.map(&:title)
    end

    def current_phases_label
      block_text("current_phases", count: current_phase_titles.size)
    end

    def projekt_url
      page_url(projekt.page.slug, **email_link_options)
    end

    # Newsletters link to the instance's configured origin; instances without
    # one (development) fall back to the mailer's host.
    def email_link_options
      if Setting["url"].present?
        { host: Setting["url"] }
      else
        UrlOptions.default
      end
    end

    def brand_color
      Setting.newsletter_brand_color
    end

    def text_style
      "margin:0;padding:0;font-family:#{FONT_FAMILY};font-size:16px;line-height:1.6;color:#{TEXT_COLOR};"
    end

    def block_text(key, **options)
      t("custom.newsletters.projekt_block.#{key}", **options)
    end
end

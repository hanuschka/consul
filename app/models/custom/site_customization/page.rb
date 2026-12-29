load Rails.root.join("app", "models", "site_customization", "page.rb")

class SiteCustomization::Page < ApplicationRecord
include MachineTranslatable
  include ActionView::Helpers::SanitizeHelper

  self.inheritance_column = nil

  include Imageable
  include SectionTrackable
  attr_reader :origin

  AUDITED_ATTRIBUTES = %i[
    slug status footer_position landing_show_in_top_nav landing_hide_title_and_subtitle
    landing_site_logo_follow_to_landing_page landing_navigation_link_color brand_color
    landing_navigation_over_header landing_header_title_large
  ].freeze

  # Whether a light veil, a dark veil or none sits behind the top navigation on the header image
  # of the homepage or a landing page. The colour of the navigation is a setting of its own (link
  # colour below).
  NAVIGATION_OVER_HEADER_STYLES = %w[veil veil_dark clear].freeze

  # Link colour of the top navigation over the header image, homepage and landing pages alike:
  # the dark ink of the new design.
  DEFAULT_NAVIGATION_LINK_COLOR = "#1b1f24".freeze

  # Footer and landing pages are instance configuration; projekt pages are
  # content saved by the studio editor far too often to keep every revision.
  audited only: AUDITED_ATTRIBUTES, if: :configuration_page?
  has_associated_audits
  translation_class.class_eval do
    audited(
      associated_with: :globalized_model,
      only: %i[title subtitle content header_title],
      if: lambda do |translation|
        translation.globalized_model&.configuration_page? && Audit.translation_write_audited?
      end
    )
  end

  belongs_to :projekt, touch: true

  has_many :comments, through: :projekt

  has_many :landing_projekts, class_name: 'Projekt', foreign_key: :landing_page_id
  has_many :landing_page_manager_assignments, foreign_key: :page_id, dependent: :destroy
  has_many :landing_page_managers, through: :landing_page_manager_assignments
  has_many :navbar_items, foreign_key: :landing_page_id, dependent: :destroy
  has_many :content_cards, class_name: "SiteCustomization::ContentCard",
                           foreign_key: :landing_page_id, dependent: :destroy

  has_one_attached :landing_desktop_header_image
  has_one_attached :landing_mobile_header_image

  has_one_attached :landing_desktop_header_video
  has_one_attached :landing_mobile_header_video

  has_one_attached :landing_site_logo_for_transparent_background
  has_one_attached :landing_site_logo_for_white_background

  LANDING_VIDEO_FORMATS = ["video/mp4", "video/webm"].freeze
  LANDING_VIDEO_MAX_SIZE = 50.megabytes

  # Pages linked from the public footer. footer_key is the immutable identity
  # of a footer page (slug and title are admin-editable).
  FOOTER_KEYS = %w[privacy additional_privacy conditions accessibility impressum
                   netiquette contact_us open_source accessibility_report].freeze

  validates :footer_key, uniqueness: true, inclusion: { in: FOOTER_KEYS }, allow_nil: true
  validates :landing_navigation_over_header, inclusion: { in: NAVIGATION_OVER_HEADER_STYLES }

  scope :footer_pages, -> { where(footer_key: FOOTER_KEYS).reorder(:footer_position, :id) }

  def self.adoptable_footer_page(key)
    where(projekt_id: nil).find_by("lower(slug) = ?", key)
  end

  def self.available_footer_slug(key)
    taken_slugs = where("lower(slug) LIKE ?", "#{sanitize_sql_like(key)}%").pluck(:slug).map(&:downcase)
    return key if taken_slugs.exclude?(key)

    (2..).each do |number|
      slug = "#{key}-#{number}"
      return slug if taken_slugs.exclude?(slug)
    end
  end

  def self.order_footer_pages(ordered_ids)
    pages_by_id = footer_pages.where(id: ordered_ids).index_by(&:id)

    transaction do
      ordered_ids.each_with_index do |page_id, index|
        pages_by_id[page_id.to_i]&.update_column(:footer_position, index + 1)
      end
    end
  end

  validates :landing_desktop_header_video,
            file_content_type: { allow: LANDING_VIDEO_FORMATS, if: -> { landing_desktop_header_video.attached? }},
            file_size: { less_than_or_equal_to: LANDING_VIDEO_MAX_SIZE, if: -> { landing_desktop_header_video.attached? }}
  validates :landing_mobile_header_video,
            file_content_type: { allow: LANDING_VIDEO_FORMATS, if: -> { landing_mobile_header_video.attached? }},
            file_size: { less_than_or_equal_to: LANDING_VIDEO_MAX_SIZE, if: -> { landing_mobile_header_video.attached? }}

  before_save :sanitize_title
  before_validation :normalize_subtitle
  validate :subtitle_within_limits
  before_save :capture_old_title
  before_validation :force_published_for_projekt_page
  before_save :set_published_at
  after_update :sync_projekt_name
  after_update :sync_projekt_for_global_overview
  after_commit :reindex_projekt_search, on: [:create, :update]
  before_destroy :release_landing_projekts

  scope :regular, -> {
    where(landing: false)
  }

  scope :landing, -> {
    where(landing: true)
  }

  scope :landing_show_in_top_nav, -> {
    where(landing_show_in_top_nav: true)
  }

  def draft?
    status == 'draft'
  end

  def published?
    status == 'published'
  end

  # A projekt's own page, as opposed to a landing page or a footer page. Its
  # publish state is not an admin decision: see
  # #force_published_for_projekt_page.
  def projekt_page?
    projekt_id.present? && !landing?
  end

  def configuration_page?
    !projekt_page?
  end

  def comments_count
    comments.count
  end

  def full_url
    Setting['url'].chomp('/') + "/#{slug}"
  end

  def safe_to_destroy?
    projekt.blank?
  end

  def self.order_landing_pages(ordered_array)
    ordered_array.each_with_index do |page_id, position|
      landing.find(page_id).update_column(:landing_nav_position, (position + 1))
    end
  end

  def sanitize_title
    return if title.blank?

    # strip_tags could be imporant, since we have issue with copied text with rich html
    self.title = CGI.unescapeHTML(
      strip_tags(title).strip.gsub(/\A[[:space:]]+|[[:space:]]+\z/, '')
    )
  end

  def normalize_subtitle
    return if subtitle.blank?

    self.subtitle = sanitize(
      MultilineSubtitleNormalizer.normalize(subtitle),
      tags: ["br"],
      attributes: []
    )
  end

  def subtitle_within_limits
    return if subtitle.blank?

    if MultilineSubtitleNormalizer.visible_length(subtitle) > MultilineSubtitleNormalizer::MAX_VISIBLE_LENGTH
      errors.add(:subtitle, :too_long, count: MultilineSubtitleNormalizer::MAX_VISIBLE_LENGTH)
    end

    if MultilineSubtitleNormalizer.line_break_count(subtitle) > MultilineSubtitleNormalizer::MAX_LINE_BREAKS
      errors.add(:subtitle, :too_many_lines, count: MultilineSubtitleNormalizer::MAX_LINE_BREAKS + 1)
    end
  end

  # A projekt page is never a draft: whether the projekt is visible is decided
  # by its own activation and visibility switches. An unpublished projekt page
  # hides the projekt everywhere while every visible setting says it is public,
  # so no path may leave one behind. Landing and footer pages keep their own
  # draft/published state.
  def force_published_for_projekt_page
    return unless projekt_page?

    self.status = "published"
  end

  def set_published_at
    if status_changed? && status == 'published'
      self.published_at = Time.current
    end
  end

  def section_tracking_section
    "landing_pages"
  end

  def section_tracking_user
    nil
  end

  def capture_old_title
    @old_title = projekt&.name if title_changed?
  end

  def reindex_projekt_search
    if Current.content_block_touched_projekt_ids.nil?
      projekt&.reindex_search
    end
  end

  def sync_projekt_name
    return unless projekt.present? && @old_title

    new_title = title

    projekt.update_column(:name, new_title)

    projekt.polls.each do |poll|
      next unless poll.name.present?

      suffix = poll.name.delete_prefix(@old_title).strip
      poll.update(name: [new_title, suffix.presence].compact.join(" "))
    end

    @old_title = nil
  end

  def sync_projekt_for_global_overview
    projekt&.sync_for_global_overview_from_page_changes(saved_changes)
  end

  def release_landing_projekts
    Projekt.with_hidden.where(landing_page_id: id).update_all(landing_page_id: nil)
  end
end

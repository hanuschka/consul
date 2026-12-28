class Projekts::BannerComponent < ApplicationComponent
  # The picture fills the right part of the head, 600 x 360 px at its widest.
  IMAGE_SIZE = [600, 360].freeze
  IMAGE_SIZE_2X = [1200, 720].freeze
  # More running phases than these stand behind one chip that leads to the bar of the phases.
  MAX_PHASE_CHIPS = 3

  def initialize(custom_page:, compact: false)
    @custom_page = custom_page
    @projekt = custom_page.projekt
    @compact = compact
  end

  def show_admin_controls?
    return false if @compact

    @show_admin_controls ||= show_admin_controls_for_projekt?(@projekt)
  end

  def ai_available?
    Ai::Settings.ai_available?
  end

  def generate_image_tooltip_title
    if ai_available?
      I18n.t("custom.projekts.banner_upload.generate_tooltip_title")
    else
      I18n.t("custom.projekts.banner_upload.generate_disabled_tooltip_title")
    end
  end

  def generate_image_tooltip_text
    if ai_available?
      I18n.t("custom.projekts.banner_upload.generate_tooltip_text")
    else
      I18n.t("custom.projekts.banner_upload.generate_disabled_tooltip_text")
    end
  end

  def banner_image_size_hint
    I18n.t("custom.projekts.banner_upload.min_image_size_hint",
      width: IMAGE_SIZE_2X.first, height: IMAGE_SIZE_2X.last)
  end

  def banner_image_empty_size_hint
    I18n.t("custom.projekts.banner_upload.empty_size_hint",
      width: IMAGE_SIZE_2X.first, height: IMAGE_SIZE_2X.last)
  end

  def banner_image_variant(size)
    @custom_page.image&.attachment_variant(
      resize_to_fill: size,
      saver: { quality: 85 },
      format: "jpeg"
    )
  end

  def banner_ai_generated?
    @custom_page.image&.ai_generated? == true
  end

  # An image this app's generator produced is marked in its own bytes at attach
  # time, so its marker is a fact rather than a declaration the admin may
  # revoke.
  def banner_ai_generated_in_app?
    @custom_page.image&.ai_generated_in_app? == true
  end

  def ai_marker_button_hidden?
    @custom_page.image.blank? || banner_ai_generated_in_app?
  end

  def ai_marker_tooltip_title
    I18n.t("custom.projekts.banner_upload.ai_marker_tooltip_title")
  end

  def ai_marker_tooltip_text
    I18n.t("custom.projekts.banner_upload.ai_marker_tooltip_text")
  end

  def ai_marker_tooltip_note
    I18n.t("custom.projekts.banner_upload.ai_marker_tooltip_note")
  end

  def banner_wrapper_class
    classes = ["custom-page--banner-wrapper"]
    classes << "-compact" if @compact
    classes << "-plain" if head_style.start_with?("plain")
    classes << "-clear-edge" if head_style.end_with?("clear")
    classes.join(" ")
  end

  # The setting "Gestaltung des Projektkopfs"; an unknown value keeps the pattern and the soft edge.
  def head_style
    Setting[Setting::PROJEKT_HEAD_STYLE_KEY].presence_in(Setting::PROJEKT_HEAD_STYLES) || "pattern_soft"
  end

  def show_meta_chips?
    return false if @compact
    return false unless @projekt.present?

    date_chip_text.present? || status_chips.any?
  end

  # Start and end of the projekt stand in one chip; where only one of them is shown, that one.
  def date_chip_text
    start_date = shown_date(@projekt&.show_start_date_in_frontend?, @projekt&.total_duration_start)
    end_date = shown_date(@projekt&.show_end_date_in_frontend?, @projekt&.total_duration_end)

    if start_date && end_date
      I18n.t("custom.projekts.page.sidebar.banner.date_range_chip", start: start_date, end: end_date)
    elsif start_date
      I18n.t("custom.projekts.page.sidebar.banner.start_date_chip", date: start_date)
    elsif end_date
      I18n.t("custom.projekts.page.sidebar.banner.end_date_chip", date: end_date)
    end
  end

  # The projekt above this one, where the visitor may see it: the line above the title leads back.
  def parent_projekt
    return @parent_projekt if defined?(@parent_projekt)

    parent = (@projekt&.parent unless @compact)
    @parent_projekt = (parent if parent&.page.present? && parent.visible_for?(helpers.current_user))
  end

  def phase_chips_deactivated?
    !phases_visible_in_sidebar?
  end

  def status_chips
    @status_chips ||= build_status_chips
  end

  def shown_status_chips
    status_chips.first(MAX_PHASE_CHIPS)
  end

  def more_phase_chips_count
    [status_chips.size - MAX_PHASE_CHIPS, 0].max
  end

  private

    def shown_date(shown, date)
      I18n.l(date, format: :long) if shown && date.present?
    end

    def build_status_chips
      return [] unless @projekt.present?

      if @projekt.expired?
        return [] unless @projekt.show_end_date_in_frontend?

        [{ icon: "check-circle",
           icon_style: "far",
           text: I18n.t("custom.projekts.page.sidebar.banner.projekt_completed_chip"),
           modifier: "-completed" }]
      elsif projekt_not_started?
        return [] unless @projekt.show_start_date_in_frontend?

        [{ icon: "clock",
           icon_style: "far",
           text: I18n.t("custom.projekts.page.sidebar.banner.projekt_starts_soon_chip"),
           modifier: "-upcoming" }]
      else
        running_phase_chips
      end
    end

    # Completed/upcoming status is driven by the projekt's own duration, never
    # by its phases. `expired?` covers the past end date; this covers the
    # not-yet-started case (a future start date).
    def projekt_not_started?
      @projekt.total_duration_start.present? &&
        @projekt.total_duration_start > Time.zone.today
    end

    def phases_visible_in_sidebar?
      helpers.projekt_feature?(@projekt, "sidebar.show_phases_in_projekt_page_sidebar")
    end

    # While the projekt is within its duration we keep the per-phase chips,
    # each linking to its footer tab.
    def running_phase_chips
      return [] unless phases_visible_in_sidebar? || show_admin_controls?

      @projekt.active_and_visible_projekt_phases.select(&:current?).map do |phase|
        { phase: phase,
          index: footer_tab_index_for(phase),
          icon: "circle",
          icon_style: "fas",
          text: phase.title,
          modifier: "-running" }
      end
    end

    # Position of the phase among the footer tabs the viewer gets, like the
    # sidebar links of Pages::Projekts::SidebarPhasesComponent, so the
    # data-index attribute is consumed identically by
    # FooterPhasesComponentCustom JS.
    def footer_tab_index_for(target_phase)
      tab_position =
        helpers.footer_projekt_phase_ids(@projekt).index(target_phase.id)

      tab_position ? tab_position - 1 : 0
    end
end

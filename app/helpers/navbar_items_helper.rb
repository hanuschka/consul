module NavbarItemsHelper
  def navbar_item_url(item)
    case item.kind
    when "presets"
      if item.landing_page.present?
        landing_page_preset_url(item)
      else
        global_preset_url(item)
      end
    when "projekts"
      item.projekt&.url
    when "landing_pages"
      item.linked_page&.url
    when "external"
      item.external_url
    end
  end

  def navbar_item_preset_for_landing_page?(landing_page, preset)
    return false if landing_page.blank?

    NavbarItem.for_landing_page(landing_page.id).where(kind: :presets, preset: preset).exists?
  end

  def navbar_item_link_attrs(item)
    attrs = []
    attrs << ' target="_blank" rel="noopener noreferrer"' if item.open_in_new_tab?
    attrs << ' aria-current="page"' if navbar_item_current?(item)
    attrs.join
  end

  NAVBAR_ICON_PATHS = {
    folder: '<path d="M20 20a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.69-.9L9.6 3.9A2 2 0 0 0 7.93 3H4a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2Z"/>',
    warning: '<path d="m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3"/><path d="M12 9v4"/><path d="M12 17h.01"/>',
    calendar: '<rect width="18" height="18" x="3" y="4" rx="2"/><path d="M16 2v4M8 2v4M3 10h18"/>',
    clipboard: '<rect width="8" height="4" x="8" y="2" rx="1"/><path d="M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2"/><path d="M12 11h4M12 16h4M8 11h.01M8 16h.01"/>',
    lightbulb: '<path d="M15 14c.2-1 .7-1.7 1.5-2.5 1-.9 1.5-2.2 1.5-3.5A6 6 0 0 0 6 8c0 1 .2 2.2 1.5 3.5.7.7 1.3 1.5 1.5 2.5"/><path d="M9 18h6M10 22h4"/>',
    wallet: '<path d="M19 7V4a1 1 0 0 0-1-1H5a2 2 0 0 0 0 4h15a1 1 0 0 1 1 1v4h-3a2 2 0 0 0 0 4h3a1 1 0 0 0 1-1v-2a1 1 0 0 0-1-1"/><path d="M3 5v14a2 2 0 0 0 2 2h15a1 1 0 0 0 1-1v-4"/>',
    vote: '<path d="m9 12 2 2 4-4"/><path d="M5 7c0-1.1.9-2 2-2h10a2 2 0 0 1 2 2v12H5V7Z"/><path d="M22 19H2"/>',
    message: '<path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/>',
    page: '<path d="M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7Z"/><path d="M14 2v4a2 2 0 0 0 2 2h4"/><path d="M10 9H8M16 13H8M16 17H8"/>',
    external: '<path d="M15 3h6v6M10 14 21 3M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/>',
    map_pin: '<path d="M20 10c0 6-8 12-8 12s-8-6-8-12a8 8 0 0 1 16 0Z"/><circle cx="12" cy="10" r="3"/>'
  }.freeze

  NAVBAR_PRESET_ICONS = {
    "projekts" => :folder,
    "deficiency_reports" => :warning,
    "events" => :calendar,
    "municipal_plans" => :clipboard,
    "offers" => :map_pin,
    "ideas" => :lightbulb,
    "investments" => :wallet,
    "polls" => :vote,
    "proposals" => :message
  }.freeze

  NAVBAR_PATH_ICONS = {
    "/projekts" => :folder,
    "/deficiency_reports" => :warning,
    "/projekt_events" => :calendar,
    "/municipal_plans" => :clipboard,
    "/offers" => :map_pin,
    "/ideas" => :lightbulb,
    "/investments" => :wallet,
    "/polls" => :vote,
    "/proposals" => :message
  }.freeze

  # Decorative icon in front of a top-level entry of the mobile menu, derived from what the entry links to.
  # External entries that point to this platform itself (often how modules are linked) get the icon of their target.
  def navbar_item_icon(item)
    name =
      case item.kind
      when "presets" then NAVBAR_PRESET_ICONS.fetch(item.preset.to_s, :page)
      when "projekts" then :folder
      when "external" then navbar_external_item_icon(item.external_url)
      else :page
      end

    navbar_icon_tile(name)
  end

  # The same tile for an entry of a menu without navbar items (projects, events, investments, landing pages):
  # only in the mobile menu of the new design, which is the one that draws it.
  def navbar_entry_icon(name, placement)
    return unless placement == "mobile" && Setting.new_design_enabled?

    navbar_icon_tile(name)
  end

  def navbar_icon_tile(name)
    svg = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" ' \
          'stroke-linecap="round" stroke-linejoin="round" focusable="false">' \
          "#{NAVBAR_ICON_PATHS.fetch(name)}</svg>"

    tag.span(svg.html_safe, class: "navbar-item-icon", "aria-hidden": "true")
  end

  def navbar_item_current?(item)
    return false if item.external?
    return false unless respond_to?(:request) && request.present?

    navbar_item_url(item) == request.path
  end

  def navbar_item_visible?(item, user = current_user)
    return false if item.resource_missing?

    if item.kind == "landing_pages" && !item.linked_page.published?
      return draft_landing_page_visible_in_nav?(item.linked_page, user)
    end

    return true unless item.kind == "projekts"
    return true if user&.administrator?

    visible_projekt_ids_for_navbar(user).include?(item.projekt_id)
  end

  def landing_pages_for_top_nav
    pages = SiteCustomization::Page.landing.landing_show_in_top_nav

    scope =
      if current_user&.administrator? ||
          current_user&.landing_page_manager&.manage_all_landing_pages?
        pages
      elsif current_user&.landing_page_manager.present?
        pages.published.or(
          pages.where(id: current_user.landing_page_manager.landing_page_manager_assignments.select(:page_id))
        )
      else
        pages.published
      end

    scope.order(:landing_nav_position)
  end

  private

  def navbar_external_item_icon(url)
    uri = URI.parse(url.to_s.strip)
    own_host = respond_to?(:request) && request.present? && uri.host.present? && uri.host.casecmp?(request.host)
    return :external unless uri.host.blank? || own_host

    path = uri.path.to_s
    NAVBAR_PATH_ICONS.find { |prefix, _| path == prefix || path.start_with?("#{prefix}/") }&.last || :page
  rescue URI::InvalidURIError
    :external
  end

  def draft_landing_page_visible_in_nav?(page, user)
    return false if user.blank?

    user.administrator? || user.landing_page_manager?(page)
  end

  def visible_projekt_ids_for_navbar(user)
    @visible_projekt_ids_for_navbar ||= Projekt.visible_for(user).pluck(:id).to_set
  end

  def global_preset_url(item)
    case item.preset
    when "projekts" then projekts_path
    when "events" then projekt_events_path
    when "investments" then investments_path
    when "proposals" then proposals_path
    when "polls" then polls_path
    when "deficiency_reports" then deficiency_reports_path
    when "ideas" then ideas_path
    when "municipal_plans" then municipal_plans_path
    when "offers" then offers_path
    end
  end

  def landing_page_preset_url(item)
    slug = item.landing_page.slug

    case item.preset
    when "projekts" then landing_page_projekts_path(slug)
    when "events" then landing_page_events_path(slug)
    when "investments" then landing_page_investments_path(slug)
    when "proposals" then landing_page_proposals_path(slug)
    when "polls" then landing_page_polls_path(slug)
    end
  end
end

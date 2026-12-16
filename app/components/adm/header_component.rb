class Adm::HeaderComponent < ApplicationComponent
  renders_one :hint, Adm::HintComponent
  renders_one :actions
  renders_one :after_title

  def initialize(title: nil, breadcrumbs: [], back_button_url: nil, narrow: false, compact: false, ultracompact: false, frontend_url: nil)
    @title = title
    @breadcrumbs = breadcrumbs
    @back_button_url = back_button_url
    @narrow = narrow
    @compact = compact
    @ultracompact = ultracompact
    @frontend_url = frontend_url
  end

  def before_render
    @frontend_url, @frontend_label = resolve_frontend_url_and_label
    @back_button_url ||= controller.instance_variable_get(:@back_button_url)
  end

  # Where an entry stands in the path decides whether it may move into the "…"
  # menu when the path does not fit: the first and the middle entries may, the
  # direct parent and the current page stay.
  def breadcrumb_role(index)
    last = @breadcrumbs.size - 1

    if index == last
      "current"
    elsif index == last - 1
      "parent"
    elsif index.zero?
      "first"
    else
      "middle"
    end
  end

  def collapsible_indexes
    @breadcrumbs.each_index.select { |index| breadcrumb_role(index).in?(%w[first middle]) }
  end

  def breadcrumb_item(breadcrumb, index)
    role = breadcrumb_role(index)
    is_last = role == "current"
    li_options = {
      class: ["breadcrumb-item", ("active" if is_last)].compact.join(" "),
      aria: (is_last ? { current: "page" } : {}),
      data: { "adm--breadcrumb-target": "item", breadcrumb_role: role, breadcrumb_index: index }
    }
    li_options[:id] = breadcrumb[:id] if breadcrumb[:id].present?

    content_tag(:li, **li_options) do
      breadcrumb_item_content(breadcrumb, is_last) + (is_last ? "".html_safe : divider_tag)
    end
  end

  # Holds the entries that do not fit. Hidden until the breadcrumb controller
  # moves an entry into it.
  def overflow_item
    tag.li(class: "breadcrumb-item breadcrumb-item--overflow", hidden: true,
           data: { "adm--breadcrumb-target": "overflow", controller: "adm--menu-popover" }) do
      overflow_button + overflow_menu + divider_tag
    end
  end

  def breadcrumb_item_content(breadcrumb, is_last)
    icon_html = breadcrumb[:icon].present? ? icon_tag(breadcrumb[:icon]) : "".html_safe
    label = breadcrumb[:name]

    label_html = tag.span(label, class: "breadcrumb-label")

    if is_last
      tag.span { icon_html + label_html }
    elsif breadcrumb[:url].blank?
      tag.span { icon_html + label_html }
    else
      link_to breadcrumb[:url] do
        icon_html + label_html
      end
    end
  end

  private

    def resolve_frontend_url_and_label
      t = ->(key) { I18n.t("components.adm.header_component.frontend_labels.#{key}") }

      projekt_phase = controller.instance_variable_get(:@projekt_phase)
      projekt = controller.instance_variable_get(:@projekt) || projekt_phase&.projekt

      if projekt && projekt.page&.slug.present?
        base = "/#{projekt.page.slug}"

        if projekt_phase
          url = "#{base}?projekt_phase_id=#{projekt_phase.id}#projekt-footer"
          return [url, t.call(:projekt_phase)]
        end

        return [base, t.call(:projekt)]
      end

      landing_page = controller.instance_variable_get(:@landing_page)
      return ["/#{landing_page.slug}", t.call(:landing_page)] if landing_page&.slug.present?

      if controller.class.module_parent_name == "Adm::DeficiencyReports"
        feature = Setting["deficiency_reports.feature_name"].presence
        label = feature ? I18n.t("components.adm.header_component.frontend_labels.feature", feature: feature) : t.call(:deficiency_reports)
        return [helpers.deficiency_reports_path, label]
      end

      if controller.class.module_parent_name == "Adm::Ideas"
        feature = Setting["ideas.feature_name"].presence
        label = feature ? I18n.t("components.adm.header_component.frontend_labels.feature", feature: feature) : t.call(:ideas)
        return [helpers.ideas_path, label]
      end

      if controller.class.module_parent_name == "Adm::Offers"
        label = I18n.t("components.adm.header_component.frontend_labels.view_feature",
                       feature: helpers.offers_feature_name)
        return [helpers.offers_path, label]
      end

      if controller.class.module_parent_name == "Adm::MunicipalPlans" && Setting["process.municipal_plans"].present?
        return [helpers.municipal_plans_path, t.call(:municipal_plans)]
      end

      [helpers.root_path, t.call(:default)]
    end

    def overflow_button
      tag.button(type: "button", class: "breadcrumb-overflow-button",
                 aria: { expanded: "false", controls: overflow_menu_id,
                         label: t("components.adm.header_component.more_levels") },
                 data: { action: "adm--menu-popover#toggle", "adm--menu-popover-target": "button" }) do
        tag.span("more_horiz", class: "material-symbols-outlined", aria: { hidden: true })
      end
    end

    def overflow_menu
      tag.ul(id: overflow_menu_id, class: "breadcrumb-overflow-menu",
             data: { "adm--menu-popover-target": "menu" }) do
        safe_join(collapsible_indexes.map { |index| overflow_menu_entry(@breadcrumbs[index], index) })
      end
    end

    def overflow_menu_entry(breadcrumb, index)
      tag.li(hidden: true, data: { "adm--breadcrumb-target": "menuItem", breadcrumb_index: index }) do
        if breadcrumb[:url].present?
          link_to breadcrumb[:name], breadcrumb[:url]
        else
          tag.span(breadcrumb[:name])
        end
      end
    end

    def overflow_menu_id
      "adm-breadcrumb-overflow-menu"
    end

    def divider_tag
      tag.span("arrow_forward_ios", class: "material-symbols-outlined breadcrumb-divider",
                                    aria: { hidden: true })
    end

    def icon_tag(icon_name)
      content_tag(:span, icon_name, class: "material-symbols-outlined breadcrumb-icon", aria: { hidden: true })
    end
end

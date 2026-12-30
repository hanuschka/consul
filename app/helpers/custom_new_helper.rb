module CustomNewHelper
  STUDIO_USER_VIEW_COOKIE = "studio_user_view".freeze

  # The link says where it leads. A caller that knows the project of the entry passes it:
  # wherever the way back ends on the page of that project, the link names the project.
  # A module without projects passes the name of its list (list_name) instead: wherever the
  # way back ends on that list (fallback_path), the link names the list.
  # A way back to a phase opens its list as it was left (remembered_list_path).
  def resources_back_link(fallback_path:, projekt: nil, list_name: nil)
    back_path =
      if params[:origin] == "projekt" && params[:projekt_phase_id].present?
        url_to_footer_tab(extras: { anchor: "filter-subnav" })
      elsif session[:back_path].present? && session[:back_path] != request.fullpath
        session[:back_path]
      elsif fallback_path.present?
        fallback_path
      else
        :back
      end
    back_path = remembered_list_path(back_path) || back_path

    if back_path_to_projekt?(back_path, projekt)
      named_back_link(back_path, t("custom.user_resources.sheet.back_to_projekt", name: projekt.title))
    elsif list_name.present? && same_page?(back_path, fallback_path)
      named_back_link(back_path, t("custom.user_resources.sheet.back_to_list", name: list_name))
    else
      back_link_to(back_path)
    end
  end

  # The list of a phase with the filter, the sorting, the search and the page chosen there
  # (PagesController#remember_list), if the way back leads to that very phase.
  def remembered_list_path(back_path)
    list_path = session[:list_path]
    return unless same_page?(list_path, back_path)

    phase_id = projekt_phase_id_in(back_path)
    list_path if phase_id.present? && phase_id == projekt_phase_id_in(list_path)
  end

  def projekt_phase_id_in(path)
    query = path.split("#").first.split("?", 2).second

    Rack::Utils.parse_nested_query(query)["projekt_phase_id"]
  end

  # Filters and the open phase travel in the query; only the page itself decides.
  def back_path_to_projekt?(back_path, projekt)
    return false unless projekt&.page.present?

    same_page?(back_path, page_path(projekt.page.slug))
  end

  def same_page?(path, other_path)
    return false unless path.is_a?(String) && other_path.is_a?(String)

    path.split(/[?#]/).first == other_path.split(/[?#]/).first
  end

  def named_back_link(back_path, text)
    link_to(back_path, class: "back dt-back-link") do
      tag.span(class: "icon-angle-left", "aria-hidden": "true") + text
    end
  end

  # Whether the user may open at least one administration area (devise/menu/_admin_items_new).
  def adm_menu_access?(user = current_user)
    return false if user.blank?

    user.administrator? ||
      user.projekt_manager? ||
      user.landing_page_manager? ||
      user.moderator? ||
      (feature?(:budgets) && user.valuator?) ||
      user.poll_officer? ||
      user.officing_manager? ||
      Adm::DeficiencyReports::DeficiencyReportPolicy.new(user, nil).index? ||
      Adm::MunicipalPlans::MunicipalPlanPolicy.new(user, nil).index? ||
      Adm::Ideas::IdeaPolicy.new(user, nil).index? ||
      Adm::Offers::OfferPolicy.new(user, nil).index?
  end

  def flyout_item_icon(icon_set:, material:, font_awesome:)
    if icon_set == :font_awesome
      tag.i(class: "fas #{font_awesome} fa-fw flyout-item--icon", aria: { hidden: true })
    else
      tag.span(material, class: "material-symbols-outlined flyout-item--icon", aria: { hidden: true })
    end
  end

  def custom_new_design_body_class
    css_class = Setting.new_design_enabled? ? "custom-new-design" : ""

    if Ai::Settings.ai_available?
      css_class += ' -ai-enabled'
    end

    if studio_user_view_active?
      css_class += " -preview-mode"
    end

    css_class
  end

  # The user view of the admin topbar stays on across pages and reloads until
  # the admin switches back (App.Studio.PreviewMode keeps the cookie).
  def studio_user_view_active?
    if current_user&.administrator? || current_user&.projekt_manager?
      cookies[STUDIO_USER_VIEW_COOKIE] == "1"
    else
      false
    end
  end

  def sentiment_color_style(sentiment)
    if sentiment.present?
      "background-color:#{sentiment.color};color: #{pick_text_color(sentiment.color)}"
    else
      "background-color:#ddeeff;color:#666; "
    end
  end

  def setting
    @settings_by_key ||= Setting.all.pluck(:key, :value).to_h
  end

  def google_translate_accepted?
    return false if cookies[:klaro].blank? || !cookies[:klaro].is_a?(String)

    begin
      parsed_data = JSON.parse(cookies[:klaro])
      parsed_data.is_a?(Hash) && parsed_data["google_translate_accepted"] == true
    rescue JSON::ParserError, ArgumentError => e
      Sentry.capture_exception(e)
      false
    end
  end
end

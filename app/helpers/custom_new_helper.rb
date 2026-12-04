module CustomNewHelper
  # The link says where it leads. A caller that knows the project of the entry passes it:
  # wherever the way back ends on the page of that project, the link names the project.
  def resources_back_link(fallback_path:, projekt: nil)
    back_path =
      if params[:origin] == "projekt" && params[:projekt_phase_id].present?
        url_to_footer_tab
      elsif session[:back_path].present? && session[:back_path] != request.fullpath
        session[:back_path]
      elsif fallback_path.present?
        fallback_path
      else
        :back
      end

    if back_path_to_projekt?(back_path, projekt)
      link_to(back_path, class: "back dt-back-link") do
        tag.span(class: "icon-angle-left", "aria-hidden": "true") +
          t("custom.user_resources.sheet.back_to_projekt", name: projekt.title)
      end
    else
      back_link_to(back_path)
    end
  end

  # Filters and the open phase travel in the query; only the page itself decides.
  def back_path_to_projekt?(back_path, projekt)
    return false unless back_path.is_a?(String) && projekt&.page.present?

    back_path.split(/[?#]/).first == page_path(projekt.page.slug)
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

    css_class
  end

  def sentiment_color_style(sentiment)
    if sentiment.present?
      "background-color:#{sentiment.color};color: #{pick_text_color(sentiment.color)}"
    else
      "background-color:#ddeeff;color:#666; "
    end
  end

  def setting
    Setting.all_settings_hash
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

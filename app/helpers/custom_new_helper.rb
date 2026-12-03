module CustomNewHelper
  # A caller that knows the project can name it: the link then says where it leads.
  def resources_back_link(fallback_path:, projekt_text: nil)
    if params[:origin] == "projekt" && params[:projekt_phase_id].present?
      link_to(url_to_footer_tab, class: ["back", ("dt-back-link" if projekt_text.present?)]) do
        tag.span(class: "icon-angle-left") + (projekt_text.presence || t("shared.back"))
      end
    else
      back_path =
        if session[:back_path].present? && session[:back_path] != request.fullpath
          session[:back_path]
        elsif fallback_path.present?
          fallback_path
        else
          :back
        end

      back_link_to(back_path)
    end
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

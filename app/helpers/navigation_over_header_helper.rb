module NavigationOverHeaderHelper
  # Landing pages (and the pages of their projekts) carry their own choice, every other page
  # follows the homepage setting. Unknown values fall back to the white veil.
  def navigation_over_header_style
    style = if @ui_landing_page.present?
              @ui_landing_page.landing_navigation_over_header
            else
              Setting["extended_option.general.homepage_navigation_over_header"]
            end

    style.presence_in(SiteCustomization::Page::NAVIGATION_OVER_HEADER_STYLES) || "veil"
  end

  # Without the veil or on the dark veil the logo for transparent backgrounds takes the place of
  # the regular one, but
  # only if someone uploaded it: the file Consul ships under that name is not the client's logo.
  def navigation_over_header_class
    classes = ["top-bar-wrapper--nav-#{navigation_over_header_style.dasherize}"]
    classes << "top-bar-wrapper--transparent-logo" if transparent_logo_uploaded?
    classes.join(" ")
  end

  def transparent_logo_uploaded?
    @ui_site_logo_transparent_background.present? ||
      SiteCustomization::Image.image_for("logo_header_for_transparent.png").present?
  end

  # Link colour of the top navigation while it sits over the header image, with or without the
  # veil: the homepage setting or the colour of a landing page. It ends up in a style element,
  # so anything but a hex colour falls back to the default.
  def navigation_link_color(color)
    color = color.to_s.strip
    return color if color.match?(TypedValueParser::COLOR_FORMAT)

    SiteCustomization::Page::DEFAULT_NAVIGATION_LINK_COLOR
  end

  def navigation_link_color_style(color)
    tag.style(":root { --dt-nav-link-color: #{navigation_link_color(color)}; }")
  end
end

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

  def navigation_over_header_class
    "top-bar-wrapper--nav-#{navigation_over_header_style.dasherize}"
  end
end

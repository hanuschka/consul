# "Navigation über dem Headerbild" switched the veil and the text colour at once (veil,
# clear_dark, clear_light). It now only switches the veil (veil, clear); the text colour is the
# link colour setting of the homepage or landing page again. The stored link colours had no
# effect in the new design, so they are reset to the dark ink, or to white where the page had
# light text, which keeps every page looking as it did.
class SplitNavigationOverHeaderFromLinkColor < ActiveRecord::Migration[7.2]
  DARK = "#1b1f24".freeze
  WHITE = "#ffffff".freeze
  STYLE_KEY = "extended_option.general.homepage_navigation_over_header".freeze
  COLOR_KEY = "extended_option.general.homepage_navigation_link_color".freeze

  def up
    homepage_style = select_value("SELECT value FROM settings WHERE key = #{quote(STYLE_KEY)}")
    write_setting(COLOR_KEY, homepage_style == "clear_light" ? WHITE : DARK)
    execute <<~SQL.squish
      UPDATE settings SET value = 'clear'
      WHERE key = #{quote(STYLE_KEY)} AND value IN ('clear_dark', 'clear_light')
    SQL

    change_column_default :site_customization_pages, :landing_navigation_link_color, from: "#000000", to: DARK
    execute <<~SQL.squish
      UPDATE site_customization_pages
      SET landing_navigation_link_color =
            CASE WHEN landing_navigation_over_header = 'clear_light' THEN #{quote(WHITE)} ELSE #{quote(DARK)} END,
          landing_navigation_over_header =
            CASE WHEN landing_navigation_over_header IN ('clear_dark', 'clear_light') THEN 'clear'
                 ELSE landing_navigation_over_header END
    SQL
  end

  def down
    execute <<~SQL.squish
      UPDATE site_customization_pages
      SET landing_navigation_over_header =
            CASE WHEN landing_navigation_link_color = #{quote(WHITE)} THEN 'clear_light' ELSE 'clear_dark' END
      WHERE landing_navigation_over_header = 'clear'
    SQL
    change_column_default :site_customization_pages, :landing_navigation_link_color, from: DARK, to: "#000000"

    homepage_color = select_value("SELECT value FROM settings WHERE key = #{quote(COLOR_KEY)}")
    execute <<~SQL.squish
      UPDATE settings SET value = #{quote(homepage_color == WHITE ? "clear_light" : "clear_dark")}
      WHERE key = #{quote(STYLE_KEY)} AND value = 'clear'
    SQL
  end

  private

    def write_setting(key, value)
      if select_value("SELECT 1 FROM settings WHERE key = #{quote(key)}")
        execute "UPDATE settings SET value = #{quote(value)} WHERE key = #{quote(key)}"
      else
        execute "INSERT INTO settings (key, value) VALUES (#{quote(key)}, #{quote(value)})"
      end
    end

    def quote(value)
      connection.quote(value)
    end
end

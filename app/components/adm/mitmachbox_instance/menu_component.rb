# The menu of the Mitmachbox area (/adm/mitmachbox): its start page and the
# pages for the whole instance. What concerns a single phase stays in the
# phase's tabs under Projekte.
class Adm::MitmachboxInstance::MenuComponent < Adm::BaseMenuComponent
  def aria_label
    t("adm.mitmachbox_instance.menu.aria_label")
  end

  def menu_items
    scope = "adm.mitmachbox_instance.pages"

    [
      { label: t("#{scope}.overview"),     icon: "home",           path: adm_mitmachbox_path },
      { label: t("#{scope}.alerts"),       icon: "notifications",  path: adm_mitmachbox_alerts_path },
      { label: t("#{scope}.boxes"),        icon: "local_shipping", path: adm_mitmachbox_boxes_path, active_prefix: "/adm/mitmachbox/boxes" },
      { label: t("#{scope}.dauertafel"),   icon: "image",          path: adm_mitmachbox_dauertafel_path, active_prefix: "/adm/mitmachbox/dauertafel" },
      { label: t("#{scope}.print_orders"), icon: "print",          path: adm_mitmachbox_print_orders_path }
    ]
  end

  private

    # The handbook has no section of its own for the area yet: the help entry
    # opens the community page, as in the main admin area.
    def help_section
      nil
    end
end

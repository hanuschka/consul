class Adm::Offers::MenuComponent < Adm::BaseMenuComponent
  def aria_label
    t("adm.offers.menu.aria_label")
  end

  def menu_items
    # Same order as the other areas: Home, Team, Konfiguration, then the area's own items.
    [home_item, managers_item, settings_item, categories_item, providers_item, imports_item].compact
  end

  private

    # The start page of the area, with the table of offers on it.
    def home_item
      return unless Adm::Offers::OfferPolicy.new(current_user, nil).index?

      {
        label: t("adm.offers.menu.items.home"),
        icon: "home",
        path: adm_offers_root_path,
        active_pattern: %r{\A/adm/offers(/list|/\d+(/.*)?)?\z}
      }
    end

    def imports_item
      return unless Adm::Offers::OfferPolicy.new(current_user, nil).import?

      {
        label: t("adm.offers.menu.items.imports"),
        icon: "upload_file",
        path: new_adm_offers_import_path,
        active_prefix: "/adm/offers/import"
      }
    end

    def categories_item
      return unless Adm::Offers::CategoryPolicy.new(current_user, nil).index?

      {
        label: t("adm.offers.menu.items.categories"),
        icon: "category",
        path: adm_offers_category_groups_path,
        active_prefix: "/adm/offers/categor"
      }
    end

    def providers_item
      return unless Adm::Offers::ProviderPolicy.new(current_user, nil).index?

      {
        label: t("adm.offers.menu.items.providers"),
        icon: "storefront",
        path: adm_offers_providers_path,
        active_prefix: "/adm/offers/providers"
      }
    end

    def managers_item
      return unless Adm::OfferManagerPolicy.new(current_user, nil).index?

      {
        label: t("adm.offers.menu.items.managers"),
        icon: "badge",
        path: adm_offers_managers_path,
        active_prefix: "/adm/offers/managers"
      }
    end

    def settings_item
      return unless Adm::Offers::SettingPolicy.new(current_user, nil).show?

      {
        label: t("adm.offers.menu.items.settings"),
        icon: "settings",
        path: adm_offers_settings_path
      }
    end
end

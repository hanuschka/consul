class Adm::Offers::HomeController < Adm::Offers::BaseController
  def show
    authorize Offer, :index?, policy_class: Adm::Offers::OfferPolicy

    @team_members = OfferManager.includes(user: :image).order(:id)

    @intro_text = Setting["adm.offers.intro_text"].presence ||
                  I18n.t("adm.section_settings.intro_text_defaults.offers", default: nil)
    @notice = if Setting["adm.offers.notice_active"].present?
                Setting["adm.offers.notice_message"]
              end
    @contact_persons = SectionContactPerson.for_section("offers")
    @pagy_activities, @activities = pagy(
      SectionActivity.for_section("offers").for_trackables("Offer", scoped_offers.select(:id)),
      limit: 10,
      page_key: "activity_page"
    )

    @stats = [
      { value: scoped_offers.count, label: t("adm.offers.home.stats.total"),
        icon: Adm::Section::ICONS["offers"][:material] },
      { value: scoped_offers.where(offers: { created_at: Time.current.all_week }).count,
        label: t("adm.offers.home.stats.new_this_week"), icon: "new_releases" },
      { value: scoped_offers.where(review_status: [:added, :changed]).count,
        label: t("adm.offers.home.stats.to_review"), icon: "rate_review" },
      { value: scoped_offers.published.count, label: t("adm.offers.home.stats.visible"), icon: "visibility" }
    ]

    @breadcrumbs = [
      { name: t("adm.offers.menu.items.home"), icon: "home" }
    ]
  end

  private

    def scoped_offers
      policy_scope(Offer, policy_scope_class: Adm::Offers::OfferPolicy::Scope)
    end
end

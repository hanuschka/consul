class Adm::Offers::SettingsController < Adm::Offers::BaseController
  before_action :authorize_settings, :load_breadcrumbs

  def show
  end

  def dashboard
  end

  def contact_persons
  end

  private

    def authorize_settings
      authorize [:adm, :offers, :setting], :show?
    end

    def load_breadcrumbs
      @breadcrumbs = [{ name: t("adm.offers.settings.title"), icon: "settings" }]
    end
end

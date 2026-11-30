class Adm::Offers::OffersController < Adm::Offers::BaseController
  include MapLocationAttributes
  include ImageAttributes

  before_action :set_offer, only: [:edit, :update, :destroy, :mark_checked, :suspend, :unsuspend]

  def index
    authorize Offer, :index?, policy_class: Adm::Offers::OfferPolicy

    @id_header_options = { sort: true }
    @title_header_options = { sort: true, search: true }
    @updated_at_header_options = { sort: true }
    @review_status_header_options = { filter_options: review_status_filter_options }
    @visibility_header_options = { filter_options: visibility_filter_options }

    scope = policy_scope(Offer, policy_scope_class: Adm::Offers::OfferPolicy::Scope)
              .includes(:translations, :author, :provider, categories: :translations)

    respond_to do |format|
      format.html do
        @pagy, @offers = pagy(Adm::OffersQuery.new(scope, params).call)
        @breadcrumbs = [{ name: t("adm.offers.menu.items.offers"), icon: Adm::Section::ICONS["offers"][:material] }]
      end

      format.csv do
        offers = Adm::OffersQuery.new(scope.includes(:map_location), params).call
        send_data Offers::CsvExport.call(offers),
                  filename: "#{t(".export_filename")}-#{Time.zone.today}.csv",
                  type: "text/csv; charset=utf-8"
      end
    end
  end

  def edit
    prepare_form
  end

  def update
    saved = Offer.transaction do
      @offer.update(offer_params) || raise(ActiveRecord::Rollback)
    end

    if saved
      redirect_to adm_offers_root_path, notice: t(".success")
    else
      prepare_form
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @offer.destroy!
    redirect_to adm_offers_root_path, notice: t(".success")
  end

  def mark_checked
    @offer.mark_checked!
    redirect_back fallback_location: adm_offers_root_path, notice: t(".success")
  end

  def suspend
    @offer.suspend!
    redirect_back fallback_location: adm_offers_root_path, notice: t(".success")
  end

  def unsuspend
    @offer.unsuspend!
    redirect_back fallback_location: adm_offers_root_path, notice: t(".success")
  end

  private

    def set_offer
      @offer = Offer.find(params[:id])
      authorize @offer, policy_class: Adm::Offers::OfferPolicy
    end

    def review_status_filter_options
      %w[added changed checked].map { |status| [status, t("adm.offers.offers.index.review_status.#{status}")] }
    end

    def visibility_filter_options
      Adm::OffersQuery::VISIBILITY_STATES.map { |state| [state, t("adm.offers.offers.index.visibility.#{state}")] }
    end

    def prepare_form
      @offer.build_image(user: current_user) if helpers.offers_images? && @offer.image.nil?
      @offer.build_map_location unless @offer.map_location
      @categories_by_kind = Offer::Category.includes(:translations).group_by(&:kind)
      @providers = Offer::Provider.order(:name)

      @breadcrumbs = [
        { name: t("adm.offers.menu.items.offers"), url: adm_offers_root_path,
          icon: Adm::Section::ICONS["offers"][:material] },
        { name: @offer.title.presence || t("adm.offers.offers.edit.title") }
      ]
    end

    def offer_params
      permitted = [
        :title, :short_description, :times, :costs, :registration, :location_type,
        :address, :contact_name, :contact_phone, :contact_email, :contact_website, :provider_id, :expires_on,
        { category_ids: [], map_location_attributes: map_location_attributes }
      ]
      # While images are switched off the form has no image field, so a stored image
      # must neither be replaced nor removed by a crafted request.
      permitted << { image_attributes: image_attributes } if helpers.offers_images?

      params.require(:offer).permit(*permitted)
    end
end

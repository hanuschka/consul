class OffersController < ApplicationController
  include FeatureFlags
  include Translatable
  include MapLocationAttributes
  include ImageAttributes

  feature_flag :offers, only: :index

  before_action :authenticate_user!, except: [:index, :show]

  has_orders %w[title title_desc created_at updated_at], only: :index

  def index
    authorize! :index, Offer

    @categories_by_kind = Offer::Category.includes(:translations).group_by(&:kind)
    @own_offers_filter = own_offers_filter?
    @filters_active = filter_params.values.any?(&:present?)
    listed_offers = Offer.listed_for(current_user)
    @filtered_offers = OffersQuery.new(listed_offers, filter_params, current_user).call
    @overview_map = Offers::OverviewMapService.new(@filtered_offers, all_offers: listed_offers)
    @offers = apply_order(
      @filtered_offers.includes(:translations, :image, { provider: :image }, categories: :translations)
    ).page(params[:page])
  end

  def show
    @offer = Offer.find(params[:id])
    authorize! :show, @offer

    unless can?(:update, @offer) || current_user&.offer_manager?
      check_feature_flag(:offers)
      raise ActiveRecord::RecordNotFound unless @offer.published?
    end
  end

  def new
    @offer = Offer.new
    authorize! :create, @offer
    prepare_form
  end

  def create
    @offer = Offer.new(offer_params.merge(author: current_user))
    assign_provider_on_create
    authorize! :create, @offer
    @offer.mark_for_review unless current_user.administrator?

    if @offer.save
      redirect_to offer_path(@offer), notice: t("custom.offers.create.success")
    else
      prepare_form
      render :new, status: :unprocessable_entity
    end
  end

  def edit
    @offer = Offer.find(params[:id])
    authorize! :update, @offer
    prepare_form
  end

  def update
    @offer = Offer.find(params[:id])
    authorize! :update, @offer
    @offer.provider = chosen_provider if current_user.administrator? && params[:offer].key?(:provider_id)
    @offer.mark_for_review unless current_user.administrator?

    saved = Offer.transaction do
      @offer.update(offer_params) || raise(ActiveRecord::Rollback)
    end

    if saved
      redirect_to offer_path(@offer), notice: t("custom.offers.update.success")
    else
      prepare_form
      render :edit, status: :unprocessable_entity
    end
  end

  def deactivate
    @offer = Offer.find(params[:id])
    authorize! :update, @offer
    @offer.deactivate!
    redirect_to offer_path(@offer), notice: t("custom.offers.deactivate.success")
  end

  def activate
    @offer = Offer.find(params[:id])
    authorize! :update, @offer
    @offer.activate!
    redirect_to offer_path(@offer), notice: t("custom.offers.activate.success")
  end

  private

    def prepare_form
      @offer.build_image(user: current_user) if helpers.offers_images? && @offer.image.nil?
      @offer.build_map_location unless @offer.map_location
      @categories_by_kind = Offer::Category.includes(:translations).group_by(&:kind)
      @providers = available_providers
    end

    def available_providers
      @available_providers ||= if current_user.administrator?
                                 Offer::Provider.includes(:image).order(:name)
                               else
                                 Offer::Provider.for_user(current_user).includes(:image).order(:name)
                               end
    end

    def chosen_provider
      provider_id = params.dig(:offer, :provider_id).presence
      available_providers.find_by(id: provider_id) if provider_id
    end

    def assign_provider_on_create
      if current_user.administrator?
        @offer.provider = chosen_provider
      else
        @offer.provider_required = true
        @offer.provider = chosen_provider || (available_providers.first if available_providers.one?)
      end
    end

    def apply_order(scope)
      case @current_order
      when "title_desc" then scope.sort_by_title(:desc)
      when "created_at" then scope.reorder(created_at: :desc, id: :desc)
      when "updated_at" then scope.reorder(updated_at: :desc, id: :desc)
      else scope.sort_by_title
      end
    end

    def filter_params
      category_filters = Offer::Category::KINDS.to_h { |kind| [kind.to_sym, []] }
      permitted = params.permit(:search, :my_posts_filter, **category_filters).to_h.symbolize_keys

      own_offers_filter? ? permitted : permitted.except(:my_posts_filter)
    end

    # "Meine Angebote" exists only for an account with offers of its own. For everyone else
    # the group is not shown and the param in an address is ignored.
    def own_offers_filter?
      return @own_offers_filter if defined?(@own_offers_filter)

      @own_offers_filter = Offer.own_for(current_user).exists?
    end

    def offer_params
      permitted = [
        :location_type, :address, :contact_name, :contact_phone, :contact_email, :contact_website, :expires_on,
        translation_params(Offer),
        { category_ids: [], map_location_attributes: map_location_attributes }
      ]
      # While images are switched off the form has no image field, so a stored image
      # must neither be replaced nor removed by a crafted request.
      permitted << { image_attributes: image_attributes } if helpers.offers_images?

      params.require(:offer).permit(*permitted)
    end
end

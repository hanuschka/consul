class ProjektPointOfInterestPinsController < ApplicationController
  include MapLocationAttributes
  include GuestUsers
  include LandingPageResolvable
  include ProjektPreviewable

  before_action :set_projekt_phase, except: [:json_data, :rate, :unrate]
  before_action :set_rateable_pin, only: [:rate, :unrate]

  # Who may rate is the phase's question (rating_permission_problem), asked in
  # set_rateable_pin, the same rule the popup shows its buttons by.
  skip_authorization_check only: [:json_data, :rate, :unrate]

  def new
    @pin = @projekt_phase.projekt_point_of_interest_pins.build
    authorize! :create, @pin

    resolve_landing_page_for_projekt(@projekt_phase.projekt)
  end

  def create
    @pin = @projekt_phase.projekt_point_of_interest_pins.new(pin_params)
    @pin.author = current_user
    @pin.entered_in_sheet = Setting.new_design_enabled?

    authorize! :create, @pin

    if @pin.save
      redirect_to @projekt_phase.url,  notice: t("custom.projekt_phases.point_of_interest_phases.pins.create.notice")
    else
      resolve_landing_page_for_projekt(@projekt_phase.projekt)

      render :new
    end
  end

  def json_data
    @pin = ProjektPointOfInterestPin.find(params[:id])

    head :not_found and return unless pin_visible?

    data = {
      resource_type: "projekt_point_of_interest_pin",
      id: @pin.id,
      title: @pin.title.presence,
      category_name: @pin.projekt_point_of_interest_category&.name,
      address: @pin.address.presence,
      description: @pin.description.presence,
      created_by_staff: @pin.created_by_staff,
      image_url: pin_image_url,
      image_ai_label_html: helpers.ai_image_label_html(@pin.image),
      image_credit_html: helpers.image_credit_html(@pin.image)
    }
    rating = helpers.pin_rating_data(@pin, current_user)
    data[:rating] = rating if rating
    data[:card] = helpers.map_popup_card(@pin)

    render json: data
  end

  def rate
    @pin.rate!(current_user, params[:value].to_s)
    render json: helpers.pin_rating_data(@pin.reload, current_user)
  rescue ArgumentError
    render json: helpers.pin_rating_data(@pin, current_user), status: :unprocessable_entity
  end

  def unrate
    @pin.withdraw_rating!(current_user)
    render json: helpers.pin_rating_data(@pin.reload, current_user)
  end

  private

    def set_rateable_pin
      @pin = ProjektPointOfInterestPin.find(params[:id])

      head :not_found and return unless pin_visible? && @pin.projekt_phase.ratings_enabled?

      if @pin.projekt_phase.rating_permission_problem(current_user).present?
        render json: helpers.pin_rating_data(@pin, current_user), status: :forbidden
      end
    end

    def set_projekt_phase
      @projekt_phase = ProjektPhase.find(params[:projekt_phase_id])
    end

    def pin_params
      params.require(:projekt_point_of_interest_pin).permit(
        :projekt_point_of_interest_category_id,
        *(:description if short_text_allowed?),
        map_location_attributes: map_location_attributes
      )
    end

    # The same rule as the footer tab that shows the map of the phase,
    # including the preview link of a hidden projekt.
    def pin_visible?
      projekt = @pin.projekt_phase.projekt
      return true if helpers.show_admin_controls_for_projekt?(projekt)

      (projekt.visible_for?(current_user) || projekt_previewable?(projekt)) &&
        projekt.projekt_phases.active.frontend_visible.exists?(@pin.projekt_phase_id)
    end

    def pin_image_url
      return unless @pin.image&.attachment&.attached?

      url_for @pin.image.attachment_variant(
        resize_to_fill: MapLocation::MAP_POPUP_STANDARD_IMAGE_SIZE,
        format: "jpeg",
        saver: { interlace: "JPEG", quality: 80 }
      )
    end

    def short_text_allowed?
      @projekt_phase.feature?("general.users_can_add_pin_short_text")
    end
end

class ProjektPointOfInterestPinsController < ApplicationController
  include MapLocationAttributes
  include GuestUsers
  include LandingPageResolvable

  before_action :set_projekt_phase, except: [:json_data]

  skip_authorization_check only: [:json_data]

  def new
    @pin = @projekt_phase.projekt_point_of_interest_pins.build
    authorize! :create, @pin

    resolve_landing_page_for_projekt(@projekt_phase.projekt)
  end

  def create
    @pin = @projekt_phase.projekt_point_of_interest_pins.new(pin_params)
    @pin.author = current_user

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

    render json: {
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
  end

  private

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

    # The same rule as the footer tab that shows the map of the phase.
    def pin_visible?
      projekt = @pin.projekt_phase.projekt
      return true if helpers.show_admin_controls_for_projekt?(projekt)

      projekt.visible_for?(current_user) &&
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

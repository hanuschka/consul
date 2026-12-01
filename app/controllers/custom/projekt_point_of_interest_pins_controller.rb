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

    render json: {}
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

    def short_text_allowed?
      @projekt_phase.feature?("general.users_can_add_pin_short_text")
    end
end

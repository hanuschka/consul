class Adm::Projekts::ProjektPointOfInterestPinsController < Adm::Projekts::BaseController
  include ImageAttributes
  include MapLocationAttributes

  before_action :set_projekt_phase
  before_action :set_pin, only: %i[edit update]

  def new
    @pin = @projekt_phase.projekt_point_of_interest_pins.new
    authorize [:adm, :projekts, @pin]

    @pin.build_map_location
    @breadcrumbs = breadcrumbs_for_action(t(".title"))
  end

  def create
    @pin = @projekt_phase.projekt_point_of_interest_pins.new(pin_params)
    @pin.author = current_user
    @pin.created_by_staff = true
    authorize [:adm, :projekts, @pin]

    if @pin.save
      redirect_to pins_path, notice: t(".success")
    else
      @pin.build_map_location unless @pin.map_location
      @breadcrumbs = breadcrumbs_for_action(t("adm.projekts.projekt_point_of_interest_pins.new.title"))
      render :new
    end
  end

  def edit
    authorize [:adm, :projekts, @pin]

    @pin.build_map_location unless @pin.map_location
    @breadcrumbs = breadcrumbs_for_action(t(".title"))
  end

  def update
    authorize [:adm, :projekts, @pin]

    if @pin.update(pin_params)
      redirect_to pins_path, notice: t(".success")
    else
      @breadcrumbs = breadcrumbs_for_action(t("adm.projekts.projekt_point_of_interest_pins.edit.title"))
      render :edit
    end
  end

  private

    def set_projekt_phase
      @projekt_phase = ProjektPhase::PointOfInterestPhase.find(params[:phase_id])
    end

    def set_pin
      @pin = @projekt_phase.projekt_point_of_interest_pins.find(params[:id])
    end

    def pin_params
      params.require(:projekt_point_of_interest_pin).permit(
        :title, :address, :description, :projekt_point_of_interest_category_id,
        map_location_attributes: map_location_attributes,
        image_attributes: image_attributes
      )
    end

    def pins_path
      projekt_point_of_interest_pins_adm_projekts_phase_path(@projekt_phase)
    end

    def breadcrumbs_for_action(action_title)
      [
        { name: @projekt_phase.projekt.page.title,
          url: details_adm_projekts_projekt_path(@projekt_phase.projekt) },
        { name: @projekt_phase.title },
        { name: t("adm.projekts.phases.projekt_point_of_interest_pins.title"),
          url: pins_path },
        { name: action_title }
      ]
    end
end

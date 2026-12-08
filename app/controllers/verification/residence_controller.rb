class Verification::ResidenceController < ApplicationController
  before_action :authenticate_user!
  before_action :verify_verified!
  before_action :verify_lock, only: [:new, :create]
  skip_authorization_check

  def new
    @residence = Verification::Residence.new
  end

  private

    def residence_params
      params.require(:residence).permit(allowed_params)
    end

    def allowed_params
      [:document_number, :document_type, :date_of_birth, :postal_code, :terms_of_service]
    end
end

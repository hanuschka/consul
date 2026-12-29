load Rails.root.join("app", "controllers", "verification", "residence_controller.rb")

class Verification::ResidenceController < ApplicationController
  include HasRegisteredAddress

  def new
    current_user_attributes = current_user.attributes.transform_keys(&:to_sym).slice(*allowed_params)

    if current_user.registered_address.present?
      params[:form_registered_address_city_id] = current_user.registered_address.registered_address_city_id
      params[:form_registered_address_street_id] = current_user.registered_address.registered_address_street_id
      params[:form_registered_address_id] = current_user.registered_address.id
    end

    @residence = Verification::Residence.new(current_user_attributes)
  end

  def create
    @residence = Verification::Residence.new(
      residence_params.merge(user: current_user, registered_address_id: params[:form_registered_address_id])
    )
    process_temp_attributes_for(@residence)

    if @residence.save
      NotificationServices::NewManualVerificationRequestNotifier.call(current_user.id) if Setting["feature.melderegister"].blank?
      redirect_to session.delete(:verification_return_path).presence || account_path,
                  notice: t("custom.verification.residence.create.flash.success_manual")
    else
      if Setting["feature.melderegister"].present? && @residence.user.verified?
        NotificationServices::UserReverificationFailedNotifier.call(@residence.user.id)
        @residence.user.unverify!
      elsif Setting["feature.melderegister"].present?
        Mailer.user_verification_failed(@residence.user).deliver_later
      end
      render :new #, alert: t("custom.verification.residence.create.flash.error")
    end
  rescue RemoteCensusApi::Unavailable
    flash.now[:alert] = t("custom.verification.residence.create.flash.register_unavailable")
    render :new
  end

  private

    def allowed_params
      [
        :first_name, :last_name, :gender, :date_of_birth,
        :city_name, :plz, :street_name, :street_number, :street_number_extension,
        :document_type, :document_last_digits,
        :terms_data_storage, :terms_data_protection, :terms_general, :terms_older_than_14,
        :registered_address_id, :terms_of_service
      ]
    end

    def verify_verified!
      # allows reverification
    end
end

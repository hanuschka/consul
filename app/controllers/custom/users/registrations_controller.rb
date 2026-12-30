load Rails.root.join("app", "controllers", "users", "registrations_controller.rb")

class Users::RegistrationsController < Devise::RegistrationsController
  include HasRegisteredAddress
  include AuthWindowLocation

  before_action only: [:edit, :update] do
    redirect_to account_path if current_user.phone_account?
  end

  def create
    build_resource(sign_up_params)
    resource.registering_from_web = true
    process_temp_attributes_for(resource)

    resource_valid = resource.valid?
    unconfirmed_user = unconfirmed_user_with_same_email

    if unconfirmed_user.present?
      unconfirmed_user.resend_confirmation_instructions

      redirect_to new_user_registration_path,
        notice: t("custom.devise_views.users.registrations.create.email_taken_by_unconfirmed_account")
    elsif resource_valid
      super do |user|
        user.send_welcome_email if user.persisted? && pending_invitation.present?
      end
      if @user.citizen?
        Verifications::CreateXML.create_verification_request(@user.id, params[:user][:document_last_digits])
      else
        @user.update_column(:bam_letter_verification_code, rand(11111111..99999999)) unless @user.bam_letter_verification_code.present?
        Verifications::CreateXML.create_verification_letter(@user)
      end
    else
      render :new
    end
  end

  # One click makes the visitor a guest, without a name or consents, just as every page of a guest
  # phase does on its own (auto_sign_in_guest_for, CON-3642). Only the session key is set: the guest
  # is stored with the first contribution, so following the link stores nothing.
  # This controller does not include GuestUsers: current_user knows accounts only.
  def sign_in_guest
    taking_part = current_user.present? || session[:guest_user_id].present?
    session[:guest_user_id] = "guest_#{SecureRandom.uuid}" unless taking_part || bot_request?
    return reload_window_page if request.format.js?

    notice = t("custom.devise_views.users.registrations.sign_in_guest.success") unless taking_part
    redirect_to guest_return_path, notice: notice
  end

  def sign_out_guest
    session.delete(:guest_user_id)
    redirect_to root_path, notice: t("custom.devise_views.users.registrations.sign_out_guest.success")
  end

  def user_verification_code
    @user = current_user
  end

  def check_user_verification_code
    @user = current_user
    if params[:user] &&
        params[:user][:bam_letter_verification_code] &&
        params[:user][:bam_letter_verification_code].to_i == @user.bam_letter_verification_code

      current_user.update( verified_at: Time.now )
      redirect_to root_path, notice: t('custom.sign_up.check_user_verification_code.user_verified')
    else
      @user.errors.add(:bam_letter_verification_code, :not_valid)
      render :user_verification_code
    end
  end

  protected

    def after_sign_up_path_for(resource)
      case pending_invitation&.role_type
      when nil
        super
      when "ProjektManager"
        adm_projekts_root_path
      else
        adm_root_path
      end
    end

    def build_resource(hash = {})
      super
      resource.skip_confirmation! if pending_invitation.present?
    end

  private

    # The intended path of the note, else the page the link was on. Devise keeps only the path of
    # an intended address, and url_from refuses a page of another site.
    def guest_return_path
      if params[:intended_path].present?
        store_location_for(:user, CGI.unescape(params[:intended_path]))
        path = stored_location_for(:user)
        return path if path.present?
      end

      url_from(request.referer) || root_path
    end

    def unconfirmed_user_with_same_email
      email = resource.email.to_s.strip.downcase
      return if email.blank?

      user = User.find_by(email: email)
      user if user.present? && !user.confirmed?
    end

    def pending_invitation
      return @pending_invitation if defined?(@pending_invitation)

      token = params[:invitation_token]
      return @pending_invitation = nil if token.blank?

      pending = PendingRoleAssignment.find_by_invitation_token(token)
      return @pending_invitation = nil if pending.nil?

      email = params.dig(:user, :email)&.strip&.downcase
      return @pending_invitation = nil if email != pending.email

      @pending_invitation = pending
    end

    def sign_up_params
      set_address_attributes

      params[:user].delete(:redeemable_code) if params[:user].present? &&
                                                params[:user][:redeemable_code].blank?

      drop_incomplete_date_of_birth

      params.require(:user).permit(:username, :email,
                                   :first_name, :last_name,
                                   :city_name, :plz, :street_name, :street_number, :street_number_extension,
                                   :registered_address_id,
                                   :gender, :date_of_birth,
                                   :document_type, :document_last_digits,
                                   :password, :password_confirmation,
                                   :newsletter, :terms_of_service, :terms_data_storage, :terms_data_protection, :terms_general,
                                   :locale,
                                   :redeemable_code,
                                   individual_group_value_ids: [])
    end

    def drop_incomplete_date_of_birth
      return if params[:user].blank?

      keys = %w[date_of_birth(1i) date_of_birth(2i) date_of_birth(3i)]
      return unless keys.any? { |key| params[:user][key].blank? }

      keys.each { |key| params[:user].delete(key) }
    end
end

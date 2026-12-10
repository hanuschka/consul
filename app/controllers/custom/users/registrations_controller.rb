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
      new_unique_stamp = resource.prepare_unique_stamp
      existing_user_with_same_stamp = User.find_by(unique_stamp: new_unique_stamp) if new_unique_stamp.present?

      if new_unique_stamp.present? && existing_user_with_same_stamp.present?
        Mailer.existing_stamp_notify_existing_user(existing_user_with_same_stamp).deliver_later
        Mailer.existing_stamp_notify_new_user(resource.email).deliver_later

        redirect_to new_user_registration_path,
          alert: t("custom.devise_views.users.registrations.create.existing_user_with_same_stamp")
      else
        super do |user|
          user.send_welcome_email if user.persisted? && pending_invitation.present?
        end
      end
    else
      render :new
    end
  end

  # As a page, and as the form of the sign-in window on the same page (js, CON-3642).
  def sign_in_guest
    return reload_window_page if request.format.js? && taking_part?

    redirect_to root_path if current_user.present?

    store_intended_path
    @guest_user = User.new(guest: true)
  end

  def create_guest
    return create_guest_in_window if request.format.js?

    success = t("custom.devise_views.users.registrations.sign_in_guest.success")

    if current_user.present?
      redirect_to after_sign_in_path_for(current_user), notice: success
    elsif save_guest
      redirect_to after_sign_in_path_for(@guest_user), notice: success
    else
      render :sign_in_guest
    end
  end

  def sign_out_guest
    session.delete(:guest_user_id)
    redirect_to root_path, notice: t("custom.devise_views.users.registrations.sign_out_guest.success")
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

    def save_guest
      guest_key = "guest_#{SecureRandom.uuid}"
      @guest_user = initialize_guest_user(guest_key)
      return false unless @guest_user.save

      session[:guest_user_id] = guest_key
      true
    end

    # The window goes on with the page the visitor is on; a refusal is shown inside the window.
    # This controller does not include GuestUsers: current_user knows accounts only, a guest
    # is known by the key in the session.
    def taking_part?
      current_user.present? || session[:guest_user_id].present?
    end

    def create_guest_in_window
      if taking_part?
        reload_window_page
      elsif save_guest
        @redirect_path = take_window_intended_path
        render template: "users/auth_window/signed_in"
      else
        @window_message = t("custom.auth_window.failed")
        render :sign_in_guest
      end
    end

    # invisible_captcha answers a form that was sent too fast with a redirect back. The window
    # offers the form again instead, which also gives it the new timestamp the next try needs.
    def on_timestamp_spam(options = {})
      return super unless request.format.js? && action_name == "create_guest"

      # A filter runs before Rails takes the formats from the request; without them the page
      # would be rendered instead of the answer for the window.
      self.formats = request.formats.filter_map(&:ref)
      @guest_user = User.new(guest: true)
      @window_message = InvisibleCaptcha.timestamp_error_message
      render :sign_in_guest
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

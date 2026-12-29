load Rails.root.join("app", "controllers", "account_controller.rb")

class AccountController < ApplicationController
  include ImageAttributes
  include HasRegisteredAddress

  def show
    load_account_page

    render account_page_template
  end

  def refresh_activities; end

  def update_username
    if @account.update(username: params.dig("user", "username"))
      render json: { name: @account.name, username: @account.username }
    else
      render json: { errors: @account.errors.full_messages }, status: :unprocessable_entity
    end
  end

  def update
    if @account.update(account_params)
      respond_to do |format|
        format.html do
          redirect_to account_path(view: account_view_param),
                      notice: account_message || t("flash.actions.save_changes.notice")
        end
        format.js do
          @account_message = account_message
          @account_header_picture = account_header_picture
          @account_saved_picture = account_saved_picture
          render
        end
      end
    else
      @account.errors.delete(:organization)
      load_account_page

      render account_page_template, status: :unprocessable_entity
    end
  end

  def edit_details
    head :not_found unless @account.extended_registration?
  end

  def update_details
    head :not_found unless @account.extended_registration?

    process_temp_attributes_for(@account)


    @account.update(reverify: true)

    if @account.update(user_params)
      Setting["feature.melderegister"].present? ? @account.reverify! : @account.unverify!
      redirect_to account_path, notice: t("flash.actions.save_changes.notice")
    else
      render :edit_details
    end
  rescue RemoteCensusApi::Unavailable
    @account.reload.unverify!
    redirect_to account_path, alert: t("custom.verification.residence.create.flash.saved_without_check")
  end

  # The note "enter missing data" of a phase opens this in the window on its page
  # (LinksHelper#link_to_enter_missing_user_data): what the phase asks for and the account may
  # fill in itself, saved by update_missing_data. Everything else, and the page without
  # scripts, is the verification.
  def missing_data
    phase = ProjektPhase.find_by(id: params[:projekt_phase_id])
    @missing_data_fields = Array(phase&.missing_user_data_fields(@account))
                           .select { |field| Users::MissingDataForm.fillable?(@account, field) }

    respond_to do |format|
      format.js do
        if @missing_data_fields.any?
          @missing_data_return_to = missing_data_return_path
          render
        else
          render js: "window.location.href = #{verification_path.to_json};"
        end
      end
      format.html { redirect_to verification_path }
    end
  end

  # What the account lacks, sent from the page where the citizen stands: the postcode or the
  # date of birth a restriction asks for under a poll, name and address on "Mein Konto"
  # (Users::MissingDataForm). The window on that page asks for JSON and stays; without
  # scripts the form leads back to the page.
  def update_missing_data
    form = Users::MissingDataForm.new(missing_data_params.merge(user: @account))

    if form.save
      check_completed_account
      flash[:notice] = t("custom.account.missing_data.saved")

      respond_to do |format|
        format.html { redirect_to missing_data_return_path }
        format.json { render json: { saved: true } }
      end
    else
      messages = form.errors.map(&:message)

      respond_to do |format|
        format.html { redirect_to missing_data_return_path, alert: messages.join(" ") }
        format.json { render json: { errors: messages }, status: :unprocessable_entity }
      end
    end
  end

  def disconnect_identity
    current_user.identities.where(provider: params[:provider]).destroy_all

    redirect_to account_path(view: "settings"), notice: t("custom.account.connected_accounts.disconnected")
  end

  private

    def load_account_page
      @account_individial_groups_hard = IndividualGroup.hard
      @account_individial_groups_soft = IndividualGroup.soft
      @account_individual_group_values = @account.individual_group_values
      @projekt_subscriptions = ProjektSubscription.active_for_user(current_user).to_a
      @notifications =
        if params[:notifications] == "read"
          current_user.notifications.read
        else
          current_user.notifications.unread
        end
      @unread_notifications_count = current_user.notifications.where(read_at: nil).count
      @read_notifications_count = current_user.notifications.where.not(read_at: nil).count
      @account_view = account_view_param == "settings" ? :settings : :overview
      @mitmachbox_notifications_shown = Adm::MitmachboxInstancePolicy.new(current_user, :mitmachbox_instance).section?
      @mitmachbox_notification_settings = mitmachbox_notification_settings if @mitmachbox_notifications_shown
    end

    # "Mein Konto" has two views: the overview and the settings.
    def account_view_param
      "settings" if params[:view] == "settings"
    end

    # What a changed picture answers; the switches answer in their own row (account_page.js).
    def account_message
      changes = params[:account] || {}

      if changes[:background_image].present?
        t("custom.account.show.feedback.background_saved")
      elsif changes.dig(:image_attributes, :_destroy).to_s == "1"
        t("custom.account.show.feedback.avatar_removed")
      elsif changes[:image_attributes].present?
        t("custom.account.show.feedback.avatar_saved")
      end
    end

    # A saved picture is answered at its own button in the head, not by a message above it.
    def account_saved_picture
      changes = params[:account] || {}

      if changes[:background_image].present?
        "background"
      elsif changes[:image_attributes].present? && changes.dig(:image_attributes, :_destroy).to_s != "1"
        "avatar"
      end
    end

    # A new profile picture is also the picture in the header (same variant as there).
    def account_header_picture
      return if params.dig(:account, :image_attributes).blank?

      @account.reload.image&.variant(:popup)
    end

    # The admin's own Mitmachbox mail switches (GET /membership as the acting
    # admin), nil when the read fails: the card then says the platform cannot
    # be reached and the rest of the page stays.
    def mitmachbox_notification_settings
      settings = ::Mitmachbox::Client.new(acting_user: current_user).notification_settings.find
      settings.is_a?(Hash) ? settings : nil
    rescue ::Mitmachbox::Error => e
      Rails.logger.warn("[Mitmachbox] account notification settings unavailable: #{e.class}: #{e.message}")
      nil
    end

    def account_page_template
      Setting.new_design_enabled? ? :show_new : :show
    end

    def account_params
      process_individual_group_values_param
      params.require(:account).permit(allowed_params)
    end

    def process_individual_group_values_param
      if params.dig("account", "individual_group_value_ids").present?
        @account.individual_group_values.where(individual_group_id: IndividualGroup.hard).ids.each do |id|
          params["account"]["individual_group_value_ids"].push(id)
        end
      end
    end

    def allowed_params
      if @account.organization?
        [:phone_number, :email_on_comment, :email_on_comment_reply, :newsletter,
         organization_attributes: [:name, :responsible_name]]
      else
        [
         :username, :public_activity, :public_interests, :email_on_comment,
         :email_on_comment_reply, :email_on_direct_message, :email_digest, :newsletter,
         :official_position_badge, :recommended_debates, :recommended_proposals,
         :show_in_users_overview,
         :adm_email_on_new_comment, :adm_email_on_new_proposal, :adm_email_on_new_budget_investment,
         :adm_email_on_new_debate, :adm_email_on_new_deficiency_report,
         :adm_email_on_new_manual_verification, :adm_email_on_new_topic,
         :adm_email_on_new_formular_answer,
         :background_image,
         individual_group_value_ids: [],
         image_attributes: image_attributes
        ]
      end
    end

    def missing_data_params
      params.fetch(:missing_data, {})
            .permit(:plz, :birth_date, :first_name, :last_name, :street_name, :street_number, :city_name)
            .to_h.symbolize_keys
    end

    # Where the instance checks accounts against the register of residents, an account that
    # has all its data now is checked right away, as after the form "Daten aktualisieren".
    # A verified account stays as it is: the window only fills what was empty. The area the
    # postcode gave stays where the check does not confirm the account.
    def check_completed_account
      return if Setting["feature.melderegister"].blank?
      return if @account.verified? || !@account.data_complete?

      geozone_id = @account.geozone_id
      @account.reverify!
      @account.update_columns(geozone_id: geozone_id) unless @account.verified?
    rescue RemoteCensusApi::Unavailable
      @account.reload
    end

    # Back to where the form stood: a path of this platform, nothing else.
    def missing_data_return_path
      path = params[:return_to].to_s

      path.match?(%r{\A/(?![/\\])}) ? path : account_path
    end

    def user_params
      set_address_attributes

      params.require(:user).permit(
        :username,
        :first_name, :last_name,
        :city_name, :plz, :street_name, :street_number, :street_number_extension,
        :registered_address_id,
        :gender, :date_of_birth,
        :document_type, :document_last_digits
      )
    end
end

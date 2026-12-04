# frozen_string_literal: true

# The head of an account: on "Mein Konto" (edit_mode, with the three pencils) and on the
# public profile. A low band (the background image of the user, else a soft band in the
# colour of the instance), the picture on the left, beside it the name, since when, and
# where the account stands as marks.
#
# The marks follow the two settings of the backend (data completeness, verification). On
# the own account the mark of missing data names the fields and leads to the form; on a
# public profile it only says that data is missing, as before.
class Users::ProfileBannerComponent < ApplicationComponent
  # What User#data_complete? asks for, in the order of the form.
  DATA_FIELDS = %i[first_name last_name date_of_birth street_name street_number plz city_name].freeze
  # Street, number and town are named as one: the address.
  ADDRESS_FIELDS = %i[street_name street_number city_name].freeze
  # So many missing things the mark names; with more it gives the number of fields.
  NAMED = 3

  # "Mein Konto" puts the links to its views at the foot of the head.
  renders_one :navigation

  def initialize(user:, edit_mode: false)
    @user = user
    @edit_mode = edit_mode
  end

  def own?
    @edit_mode && @user == current_user
  end

  def data_state?
    Setting["extra_fields.verification.show_data_completeness_status"].present?
  end

  def verification_state?
    Setting["extra_fields.verification.show_verification_status"].present?
  end

  def missing_fields
    @missing_fields ||= DATA_FIELDS.select { |field| @user.public_send(field).blank? }
  end

  # The missing fields by name, the parts of the address as one.
  def missing_names
    @missing_names ||= missing_fields.map do |field|
      if ADDRESS_FIELDS.include?(field)
        t("custom.account.show.state.address")
      else
        User.human_attribute_name(field)
      end
    end.uniq
  end

  def missing_text
    if missing_names.size > NAMED
      t("custom.account.show.state.missing_count", count: missing_fields.size)
    else
      t("custom.account.show.state.missing", fields: missing_names.join(", "))
    end
  end

  # Where the missing data is given: the form of the account where the instance has the
  # extended registration, else the data match that the card "Verifizierung" leads to.
  def complete_path
    @user.extended_registration? ? edit_details_account_path : verification_path
  end
end

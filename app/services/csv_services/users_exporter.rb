module CsvServices
  class UsersExporter < CsvServices::BaseService
    require "csv"
    include AdminHelper
    include UsersHelper

    def initialize(users)
      @users = users
    end

    def call
      CSV.generate(headers: true, col_sep: ";", force_quotes: true, encoding: "UTF-8") do |csv|
        csv << headers

        @users.each do |user|
          csv << row(user)
        end
      end
    end

    private

      def headers
        [
          "Id", "Username", "Email", "Vorname", "Nachname",
          "Stadt", "Adresse", "Postleitzahl",
          "Dokument", "Dokument (4 letzten Ziffern)",
          "Nutzer angelegt am", "letzter Login am",
          "Geschlecht", "Geburtsdatum", "Rollen", "Unique Stamp", "Verifiziert am", "Newsletter", "Reverifizieren"
        ]
      end

      def row(user)
        user_row = [
          user.id, sanitize_for_csv(user.name), sanitize_for_csv(user.email), sanitize_for_csv(user.first_name), sanitize_for_csv(user.last_name),
          sanitize_for_csv(user.city_name), sanitize_for_csv(user.formatted_address), user.plz,
          sanitize_for_csv(user.document_type), sanitize_for_csv(user.document_last_digits),
          I18n.l(user.created_at, format: "%d.%m.%Y"), last_sign_in_date_formatted(user, "%d.%m.%Y")
        ]

        user_row.push(user.gender.present? ? I18n.t("custom.devise_views.users.gender.#{user.gender}") : "")
        user_row.push(user.date_of_birth.present? ? I18n.l(user.date_of_birth, format: "%d.%m.%Y") : "")
        user_row.push(display_user_roles(user))
        user_row.push(user.erased? ? "" : user.unique_stamp.to_s)
        user_row.push(user.verified_at.present? ? I18n.l(user.verified_at, format: "%d.%m.%Y") : "")
        user_row.push(user.newsletter ? "Ja" : "Nein")
        user_row.push(I18n.t("shared.#{user.reverify ? 'yes' : 'no'}"))

        user_row
      end
  end
end

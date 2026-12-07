module CsvServices
  class DeficiencyReportsExporter < CsvServices::BaseService
    require "csv"

    def initialize(deficiency_reports)
      @deficiency_reports = deficiency_reports
    end

    def call
      CSV.generate(headers: true, col_sep: ";", force_quotes: true, encoding: "UTF-8") do |csv|
        csv << headers

        @deficiency_reports.each do |deficiency_report|
          csv << row(deficiency_report)
        end
      end
    end

    private

      def headers
        [
          "ID", "Sichtbarkeit", "Autor",
          "Titel", "Beschreibungstext",
          "Status", "Standort",
          "Kategorie", "Unterkategorie",
          "Gebiet",
          "Sachbearbeiter*in", "Zugewiesen an",
          "Video URL", "Meldung im Namen von", "Erfasst von",
          "Erstellt am",
          "Offizielle Antwort",
          *("Antwort an die meldende Person" if DeficiencyReport.separate_reporter_answer?)
        ]
      end

      def row(dr)
        [
          dr.id, dr.admin_accepted, sanitize_for_csv(dr.author.username),
          sanitize_for_csv(dr.title), sanitize_for_csv(strip_tags(dr.description)),
          dr.status&.title, sanitize_for_csv(dr.map_location&.approximated_address),
          dr.category&.name, dr.subcategory&.name,
          dr.district&.name,
          sanitize_for_csv(dr.responsible&.name), dr.assigned_at,
          sanitize_for_csv(dr.video_url), sanitize_for_csv(dr.on_behalf_of),
          sanitize_for_csv(dr.on_behalf_of_account_linked? ? dr.recorded_by.username : nil),
          dr.created_at,
          strip_tags(dr.official_answer),
          *(sanitize_for_csv(strip_tags(dr.reporter_answer)) if DeficiencyReport.separate_reporter_answer?)
        ]
      end
  end
end

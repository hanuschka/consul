# Writes the admin's review-step edits onto the projekt the copy just produced.
#
# It runs after the copy rather than before it because the bundle is read
# verbatim by the copier: changing a serialized graph in flight is how a
# reference ends up pointing at a record that was never written.
#
# Every change is written on its own, so one that fails cannot take the others
# with it. A change that does not reach the projekt — including a date that
# cannot be read — is returned in unapplied_changes for the import to warn
# about, because the projekt otherwise looks as if the admin had kept the
# source's value.
class ProjektImports::ApplyBundleOverlayService < ApplicationService
  def initialize(projekt:, overlay:, id_map:, locale:)
    @projekt = projekt
    @overlay = overlay || {}
    @id_map = id_map
    @locale = locale.to_s
    @unapplied_changes = []
  end

  # The copier renamed the projekt and restored its page title through records
  # of its own, so the values compared against are read fresh.
  def call
    projekt.reload

    apply_name
    apply_date("starts_at", :total_duration_start)
    apply_date("ends_at", :total_duration_end)
    Array(overlay["phase_names"]).each { |entry| apply_phase_name(entry) }

    ServiceResult.success(projekt: projekt, unapplied_changes: unapplied_changes)
  end

  private

    attr_reader :projekt, :overlay, :id_map, :locale, :unapplied_changes

    def apply_name
      name = overlay["name"].presence
      return if name.blank?

      write_projekt_attribute(:name, name)
      write_page_title(name)
    rescue StandardError => e
      record_unapplied_change({ field: :name }, e)
    end

    # The review form posts ISO dates only, so anything else is unreadable
    # rather than a date for Date.parse to guess at.
    def apply_date(field, attribute)
      value = overlay[field]
      return if value.blank?

      write_projekt_attribute(attribute, Date.iso8601(value.to_s))
    rescue StandardError => e
      record_unapplied_change({ field: field.to_sym }, e)
    end

    # A write that fails leaves its value assigned on the projekt, and the next
    # change's save would carry it along and fail as well.
    def write_projekt_attribute(attribute, value)
      return if projekt[attribute] == value

      projekt.update!(attribute => value)
    rescue StandardError
      projekt.restore_attributes
      raise
    end

    def write_page_title(name)
      page = projekt.page
      return if page.blank?
      return if page.title == name

      page.update!(title: name)
    end

    # The tab name is a translated column, so it is written in the import's own
    # locale — the same one the review form read it in. The name the phase
    # shows is read before the write, which leaves the attempted one behind on
    # the record when it fails.
    def apply_phase_name(entry)
      requested_name = entry["name"].to_s.strip
      return if requested_name.blank?

      phase = copied_phase_for(entry["source_id"])

      if phase.blank?
        unapplied_changes << { field: :phase_name, requested_name: requested_name }
        return
      end

      current_name = I18n.with_locale(locale) { phase.phase_tab_name }
      stored_name = phase.translation_for(locale, false)&.phase_tab_name
      return if stored_name == requested_name

      I18n.with_locale(locale) { phase.update!(phase_tab_name: requested_name) }
    rescue StandardError => e
      record_unapplied_change(
        { field: :phase_name, current_name: current_name, requested_name: requested_name }.compact,
        e
      )
    end

    def copied_phase_for(source_id)
      copy_id = id_map&.copy_id_for(ProjektPhase, source_id)
      return nil if copy_id.blank?

      projekt.projekt_phases.find_by(id: copy_id)
    end

    def record_unapplied_change(change, error)
      Rails.logger.error(
        "[ProjektImports::ApplyBundleOverlayService] #{change[:field]}: #{error.class}: #{error.message}"
      )

      unapplied_changes << change
    end
end

class ModalNotification < ApplicationRecord
  translates :title, :html_content
  include Globalizable

  audited
  has_associated_audits
  translation_class.class_eval do
    audited(
      associated_with: :globalized_model,
      only: %w[title html_content],
      if: ->(_translation) { Audit.translation_write_audited? }
    )
  end

  # An empty "Aktiv von" means from the moment it is saved, an empty
  # "Aktiv bis" means without an end.
  scope :active, ->(day = Time.zone.today) {
    where("active_from IS NULL OR active_from <= ?", day)
      .where("active_to IS NULL OR active_to >= ?", day)
      .order(created_at: :desc)
  }

  def self.current
    active.first
  end
end

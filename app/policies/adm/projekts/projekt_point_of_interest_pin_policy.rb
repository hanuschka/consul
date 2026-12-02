class Adm::Projekts::ProjektPointOfInterestPinPolicy < ApplicationPolicy
  include Adm::Projekts::PermissionCheck

  def create?
    manage_permitted?
  end

  # Pins of a Masterportal collection are kept in sync from the Masterportal.
  def update?
    manage_permitted? && @record.masterportal_pin_id.blank?
  end

  class Scope < Scope
    def resolve
      scope.all
    end
  end

  private

    def projekt_from_record
      @record.projekt_phase&.projekt
    end
end

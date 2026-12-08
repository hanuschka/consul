# The team of the offers area: administrators and the people already in the team add and
# remove members, as officers with management rights do in the other areas.
class Adm::OfferManagerPolicy < ApplicationPolicy
  def index?
    @user&.administrator? || @user&.offer_manager? || false
  end

  def create?
    index?
  end

  def destroy?
    index?
  end

  class Scope < Scope
    def resolve
      return scope.all if user&.administrator? || user&.offer_manager?

      scope.none
    end
  end
end

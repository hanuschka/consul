# The instance page /adm/mitmachbox: boxes, loans and the Dauertafel belong to
# the whole instance, so only administrators see and change them.
class Adm::MitmachboxInstancePolicy < ApplicationPolicy
  def show?
    @user&.administrator?
  end

  def update?
    @user&.administrator?
  end

  # The area in the icon rail and on the admin home page: only on an instance
  # connected to the Mitmachbox.
  def section?
    show? && ::Mitmachbox.configured?
  end
end
